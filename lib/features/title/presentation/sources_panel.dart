/// The sources panel (plan 4A, 4A-7): every link to a film or an episode in
/// one ranked list, as they are found and tested.
///
/// It draws what `sources_view_controller.dart` works out.
library;

import 'dart:async' show Completer, unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEngineController,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfAction,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfOverlayRoute,
        NfToast,
        NfToastKind,
        NfToasts,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridSettingsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesPurpose, SourcesRequest;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/features/title/application/sources_debrid.dart';
import 'package:skystream/features/title/application/sources_view.dart';
import 'package:skystream/features/title/application/sources_view_controller.dart';
import 'package:skystream/features/title/presentation/sources_by_hand.dart';
import 'package:skystream/features/title/presentation/sources_details.dart';
import 'package:skystream/features/title/presentation/second_press.dart'
    show SecondPress;
import 'package:skystream/features/title/presentation/sources_panel_header.dart';
import 'package:skystream/features/title/presentation/sources_saving.dart';
import 'package:skystream/features/title/presentation/sources_search.dart';
import 'package:skystream/features/title/presentation/title_panel.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

/// Opens an address in the app it belongs to, and says whether one took it.
typedef OpenOutside = Future<bool> Function(Uri address);

/// Opens the sources panel for [request], and completes with the link that was
/// picked and what the player gets with it, or with null when the panel closes
/// without a pick.
///
/// [request] is made once for each opening: a new one is a new search.
///
/// **Saving.** With [downloads] a link is saved from its own button, and the panel
/// stays. A request that is for that alone ([SourcesPurpose.download]) lists only
/// what can be saved: a press saves it, the panel closes, and nothing plays. Both
/// are [SourcesSaving]'s.
///
/// **Where:** from below on an upright phone and in every narrow window, else at the
/// side ([showTitlePanel]).
///
/// **What stands still** are the header and the strip. Everything else scrolls
/// with the links: Details, the chips, the search, the sites that hold links
/// back until they have checked who asks, and what stands in for the links when
/// there are none. While a keyboard leaves too little room for all that, the
/// field and the links have it alone.
///
/// **It asks nobody before its first frame is drawn,** and nothing it shows
/// moves under a finger. Closing it ends every call and test.
///
/// **A pick** closes it, once: whatever is pressed after that, also while it
/// slides out, does nothing. A link that opens another app is given to
/// [openOutside] and leaves the panel as it is.
///
/// **A torrent goes through debrid first,** when that is set up (4A-R8), and is
/// saved in no other way (4E-R15). The panel stays meanwhile, and its strip says
/// each step, with Cancel. Cancel, Back and Esc give the list back; another link
/// takes the torrent's place; and whatever closes the panel ends it too, a tap
/// outside and a drag among them.
///
/// ## Focus
///
/// Its stops are `sources.<link>`, `sources.unavailable` for the line of those
/// that failed, `sources.waiting`, `sources-chip.<name>`, `sources-details`,
/// `sources-details.<line>`, `sources-details-copy`, `sources-cancel` in place
/// of `sources-details` while debrid is asked, `sources-search`,
/// `sources-search-field`, `sources-search-field.clear`,
/// `sources-search-chip.<name>`, `sources-by-hand` while a scraper is on,
/// `sources-refresh`, `sources-close` (on a TV only where none of the links can be
/// saved), those of the box of site
/// checks (`siteCheckStops` of `sources-checks`), and under a text that says why
/// there is nothing `sources-retry`, `sources-extensions`, `sources-clear`,
/// `sources-why` and `sources-name`.
///
/// On a TV it opens on the first place of the list. A keyboard starts at the
/// header, and goes on to the first link as that arrives, unless a key was
/// pressed meanwhile. When what has the focus goes, what is under it takes the
/// focus, else what is over it. The search puts it on its field as it opens,
/// and gives it back to its button. Esc puts a search with a text away first,
/// and then closes the panel. While debrid is asked, a TV's focus is on Cancel,
/// and goes back to what was pressed once that is over.
Future<SourcesPick?> openSourcesPanel(
  BuildContext context,
  SourcesRequest request, {
  PanelDownloads? downloads,
  OpenOutside openOutside = _openInItsApp,
}) => showTitlePanel<SourcesPick>(
  context,
  builder: (surface) => _SourcesPanel(
    request: request,
    surface: surface,
    downloads: downloads,
    openOutside: openOutside,
  ),
);

Future<bool> _openInItsApp(Uri address) =>
    launchUrl(address, mode: LaunchMode.externalApplication);

/// How much of the window's height the kit's sheet takes at most, and how much
/// this one leaves free of that, which makes it 85 %.
const double _sheetLess = 0.9 - 0.85;

/// A window lower than this, a phone on its side, has no height to spare.
const double _low = 480;

/// A panel from below in a low window that is as wide, one that stood open as the
/// phone was turned, has room for the strip's button in the header.
/// Half of a phone that is held upright is low as well, and hasn't. Large text
/// has none either, and there it would save nothing: the strip's own words are as
/// high as the button.
const double _wide = 560;

/// With less than this for all of the panel, as over the keyboard of a phone on
/// its side, the field and the links have it alone while someone types.
const double _tight = 260;

/// With less than this for all of the panel over a keyboard on the screen, that
/// of a phone held upright or of a tablet on its side, what stands round the
/// field makes room for the links.
const double _short = 520;

/// The list's id, which its stops begin with.
const _listId = 'sources';

/// The chips' id, which theirs begin with.
const _chipsId = 'sources-chip';

/// The id of the box of site checks, which its stops begin with.
const _checksId = 'sources-checks';

/// The stop of each thing to do where there are no links.
String _offerStop(SourcesOffer offer) => switch (offer) {
  SourcesOffer.extensions => 'sources-extensions',
  SourcesOffer.retry => 'sources-retry',
  SourcesOffer.clearFilters => 'sources-clear',
  SourcesOffer.why => 'sources-why',
  SourcesOffer.byHand => 'sources-name',
  // The header's own has the same name off a TV, which has it alone.
  SourcesOffer.close => 'sources-close-empty',
};

class _SourcesPanel extends ConsumerStatefulWidget {
  const _SourcesPanel({
    required this.request,
    required this.surface,
    required this.downloads,
    required this.openOutside,
  });

  final SourcesRequest request;
  final TitlePanelPlace surface;
  final PanelDownloads? downloads;
  final OpenOutside openOutside;

  @override
  ConsumerState<_SourcesPanel> createState() => _SourcesPanelState();
}

class _SourcesPanelState extends ConsumerState<_SourcesPanel>
    with SourcesSaving {
  @override
  SourcesRequest get request => widget.request;

  @override
  PanelDownloads? get downloads => widget.downloads;

  @override
  SourcesViewController get controller => _controller;

  @override
  SourcesDebrid get debrid => _asked;

  @override
  bool get isOver => _isOver;

  @override
  Future<bool> whenOnTop() async {
    while (mounted && !_isDone && !(_route?.isCurrent ?? true)) {
      if (!(_route?.isActive ?? true)) return false;
      await (_uncovered ??= Completer<void>()).future;
    }
    return !_isOver;
  }

  /// Who waits for what lies over the panel hears here that it has gone, or that
  /// the panel has.
  Completer<void>? _uncovered;

  void _tellUncovered() {
    _uncovered?.complete();
    _uncovered = null;
  }

  @override
  void closePanel() => _close();

  bool get _isForSaving => request.purpose == SourcesPurpose.download;

  late final _view = sourcesViewControllerProvider(widget.request);
  late final _debrid = sourcesDebridProvider(widget.request);

  /// Kept, since a finger can be lifted after the panel has gone.
  late final SourcesViewController _controller = ref.read(_view.notifier);
  late final SourcesDebrid _asked = ref.read(_debrid.notifier);

  final _scroll = ScrollController(keepScrollOffset: false);
  final _isDetailsOpen = ValueNotifier(false);

  /// What is searched for, and the focus of the field that says it.
  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'sources search');

  ModalRoute<Object?>? _route;
  Object? _routeKey;
  FocusEngineController? _engine;

  /// Whether another route lies over the panel, as far as it has heard.
  bool _isCovered = false;

  /// How many keys had gone down as the panel opened.
  int _keys = 0;

  /// Whether a link was there yet.
  bool _hadLinks = false;

  /// Whether the panel was picked from, or has closed itself.
  bool _isDone = false;

  /// How far the list was scrolled as a link was pressed that waits for debrid,
  /// the stop that had the focus then, and that of the link itself.
  double _pickedAt = 0;
  ({String pressed, String link})? _pickedFrom;

  /// On a TV the focus goes to Cancel while debrid is asked: a second OK would
  /// press that.
  final _toCancel = SecondPress();

  /// It goes back by itself once debrid has answered: an OK that was meant for
  /// Cancel would press the link.
  final _fromCancel = SecondPress();

  /// Whether another app is being opened.
  bool _isOpening = false;

  /// Whether a press means nothing any more: the panel is leaving, or gone.
  bool get _isOver => !mounted || _isDone || !(_route?.isCurrent ?? true);

  // What scrolls with the links. Kept, so that none is built again but by its
  // own part of the view.
  late final Widget _details = SourcesDetailsPart(
    request: widget.request,
    onRetry: _retry,
    onCopy: () => unawaited(_copy()),
  );
  late final Widget _chips = _Chips(request: widget.request, onToggle: _toggle);
  late final Widget _checks = _Checks(
    request: widget.request,
    onOpen: (isOpen) {
      if (!_isOver) _controller.openChecks(isOpen);
    },
    onVerify: (host) {
      if (!_isOver) _controller.verify(host);
    },
    // Asked again before each site but the first: a check opens over whatever
    // the person is on by then, and the panel may have gone.
    onVerifyAll: () {
      if (_isOver) return;
      _controller.verifyAll(
        stands: () async => mounted && await siteChecksStillShow(context),
      );
    },
    onUnsilence: (host) {
      if (!_isOver) _controller.unsilence(host);
    },
  );
  late final Widget _empty = _Empty(request: widget.request, onOffer: _take);

  /// The search among them: it keeps its field as others come and go.
  final _searchPart = GlobalKey();

  /// The strip's button keeps the focus as it goes to the header, or back from
  /// it, when a phone is turned.
  final _stripButton = GlobalKey();

  /// Whether a keyboard has left little room.
  bool _isShort = false;

  @override
  void initState() {
    super.initState();
    // A torrent picked here waits for them, so their first read starts now.
    if (canHaveTorrents(widget.request)) {
      ref.read(debridSettingsProvider.future).ignore();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      _route = route;
      // However it is closed, all of it ends as the slide out begins: a player
      // may start in the same moment.
      final (controller, asked) = (_controller, _asked);
      unawaited(
        route?.popped.then((pick) {
          controller.end();
          cancelSaving();
          _tellUncovered();
          // With a pick debrid has answered, and its last step stays as the panel
          // slides out.
          if (pick == null) asked.cancel();
        }),
      );
    }
    _routeKey = FocusMemory.routeKeyOf(context);
    if (_engine == null) {
      _engine = FocusEngine.of(context);
      _keys = _engine!.keyDowns;
    }
    final isCovered = !(route?.isCurrent ?? true);
    if (_isCovered && !isCovered) {
      _onUncovered();
      _tellUncovered();
    }
    if (_isCovered != isCovered) _controller.cover(isCovered);
    _isCovered = isCovered;
  }

  @override
  void dispose() {
    _tellUncovered();
    _scroll.dispose();
    _isDetailsOpen.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // -- The presses ------------------------------------------------------------

  void _close([SourcesPick? pick]) {
    if (_isOver) return;
    _isDone = true;
    Navigator.of(context).pop(pick);
  }

  void _pick(SourceRow row) {
    if (_isOver || _fromCancel.isResting) return;
    final pick = _controller.pick(row.id);
    if (pick == null) return;
    if (_isForSaving) return unawaited(save(pick.picked));
    if (pick.links.isNotEmpty) return _play(pick);
    _asked.cancel();
    if (pick.picked.address.isEmpty) {
      return _toast(
        AppLocalizations.of(context)!.sourcesNoLink,
        NfToastKind.error,
      );
    }
    unawaited(_openApp(pick.picked));
  }

  /// The button at the end of a link: it is saved.
  void _saveOf(SourceRow row) {
    if (_isOver || _fromCancel.isResting) return;
    final pick = _controller.pick(row.id);
    if (pick != null) unawaited(save(pick.picked));
  }

  /// Closes with [pick], a torrent once it has been through debrid.
  void _play(SourcesPick pick) {
    cancelSaving();
    switch (_asked.through(pick)) {
      case final Future<SourcesPick?> later:
        unawaited(
          later.then((pick) {
            if (pick == null || !mounted) return;
            // Another player has come up over it, say.
            _isOver ? _asked.cancel() : _close(pick);
          }),
        );
      case final SourcesPick now:
        _close(now);
    }
  }

  /// Gives the list back, while debrid is asked.
  void _cancelDebrid() {
    if (!_isOver) _asked.cancel();
  }

  /// Debrid is asked for the link [now], or no longer for the one that [was].
  ///
  /// On a TV the focus goes to the line that says how that is going, with its
  /// Cancel. From Cancel it goes back to what was pressed ([_focusPicked]).
  void _onDebrid(SourceLink? was, SourceLink? now) {
    if (_isOver) return;
    final focused = _focused;
    if (now != null) {
      if (_scroll.hasClients) _pickedAt = _scroll.offset;
      final link = '$_listId.${now.id}';
      _pickedFrom = (
        pressed: focused == '$link.download' ? focused! : link,
        link: link,
      );
      // With a keyboard on the screen, a low window shows the field and the
      // links alone, and not the line that says what debrid does.
      if (View.of(context).viewInsets.bottom > 0) _searchFocus.unfocus();
      if (widget.surface != TitlePanelPlace.tv || focused == null) return;
      _toCancel.begin();
      _focusSoon(() => ref.read(_debrid) == null ? null : sourcesCancelStop);
    } else if (focused == sourcesCancelStop) {
      _fromCancel.begin();
      _focusPicked();
    }
  }

  /// Gives the focus back to what was pressed: a button, which keeps it while its
  /// link is checked and once that is saved, or the link where the button has gone.
  ///
  /// Whoever went up to Cancel by themselves has left the list there, and it may
  /// have let go of what is far down. Then, and only then, it goes to where it
  /// stood as the link was pressed ([mayJump]).
  void _focusPicked({bool mayJump = true}) => afterFrameFocus(() {
    final (engine, route, from) = (_engine, _routeKey, _pickedFrom);
    if (_isOver || engine == null || route == null || from == null) return;
    if (_focused == null ||
        engine.focusStop(route, from.pressed) ||
        engine.focusStop(route, from.link)) {
      return;
    }
    if (!mayJump || !_scroll.hasClients) return;
    final ScrollPosition(:minScrollExtent, :maxScrollExtent) = _scroll.position;
    _scroll.jumpTo(_pickedAt.clamp(minScrollExtent, maxScrollExtent));
    _focusPicked(mayJump: false);
  }, requestFrame: true);

  /// Back or Esc, or a pointer that closes the panel, while debrid is asked.
  void _onPopRefused() =>
      _route is NfOverlayRoute<Object?> &&
          (_route! as NfOverlayRoute<Object?>).isPointerClosing
      ? _close()
      : _cancelDebrid();

  Future<void> _openApp(SourceLink link) async {
    if (_isOpening) return;
    _isOpening = true;
    var opened = false;
    try {
      final address = Uri.tryParse(link.address);
      // An add-on wrote it. An address of the web alone: another scheme could
      // start any app of this device, or open one of its files.
      final isOfTheWeb =
          address != null &&
          (address.isScheme('https') || address.isScheme('http'));
      opened = isOfTheWeb && await widget.openOutside(address);
    } on Object catch (_) {
      // Said below: no app for it, or the platform's own refusal.
    }
    _isOpening = false;
    if (!mounted || opened || _isOver) return;
    _toast(
      AppLocalizations.of(context)!.sourcesOpenFailed(link.title),
      NfToastKind.error,
    );
  }

  Future<void> _copy() async {
    if (_isOver) return;
    await Clipboard.setData(
      ClipboardData(text: ref.read(_view).details.report),
    );
    if (!mounted || _isOver) return;
    _toast(AppLocalizations.of(context)!.sourcesCopied, NfToastKind.success);
  }

  void _toast(String text, NfToastKind kind) =>
      NfToasts.of(context).show(NfToast(text, kind: kind));

  void _refresh() {
    if (!_isOver) _controller.refresh();
  }

  void _retry(SourcesFinder line) {
    if (_isOver) return;
    // Its Retry goes with this, where the line isn't the stop itself.
    if (widget.surface != TitlePanelPlace.tv &&
        _focused == sourcesLineStop(line)) {
      _focusSoon(() => _under(line));
    }
    _controller.retry(line);
  }

  void _toggle(SourceFilter chip) {
    if (!_isOver) _controller.toggle(chip);
  }

  void _toggleSection(SourceSection section) {
    if (!_isOver) _controller.openUnavailable(!(section.open ?? false));
  }

  /// Asks which title Nuvio's scrapers are to be asked for. The focus comes back
  /// to what opened the form; where that was the empty list's button, which goes
  /// with the first link, to what the panel then puts it on.
  Future<void> _searchByHand() async {
    if (_isOver) return;
    final choice = await showSourcesByHand(
      context,
      request: widget.request,
      aim: ref.read(_view).aim,
    );
    if (choice == null || !mounted || _isOver) return;
    _controller.searchByHand(choice.aim);
  }

  void _toggleSearch() =>
      ref.read(_view).isSearching ? _closeSearch() : _openSearch();

  void _openSearch() {
    if (_isOver) return;
    // To where the field will be, so that it is built and can take the focus.
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _controller.search('');
    afterFrameFocus(() {
      if (_isOver || !ref.read(_view).isSearching) return;
      _searchFocus.requestFocus();
    }, requestFrame: true);
  }

  /// The keyboard has taken the panel's room, or given it back ([isShort]).
  /// While it has it, the field stands at the top, with no Details over it.
  void _onRoom({required bool isShort}) {
    if (isShort == _isShort) return;
    _isShort = isShort;
    if (!isShort) return;
    afterFrameFocus(() {
      if (!_isOver && _isShort) _showDetails(false);
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _closeSearch() {
    if (_isOver) return;
    // What it put there goes with it.
    if (_focused?.startsWith('$sourcesSearchStop-') ?? false) {
      _focusSoon(() => sourcesSearchStop);
    }
    _search.clear();
    _controller.search(null);
  }

  void _searchFor(String text) {
    if (!_isOver) _controller.search(text);
  }

  /// Esc puts a search with a text away, and leaves the panel to the next one.
  /// While debrid is asked it ends that.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        widget.surface == TitlePanelPlace.tv ||
        _search.text.isEmpty ||
        ref.read(_debrid) != null) {
      return KeyEventResult.ignored;
    }
    _closeSearch();
    return KeyEventResult.handled;
  }

  void _toggleDetails() => _showDetails(!_isDetailsOpen.value);

  void _showDetails(bool isOpen) {
    if (_isOver) return;
    // They open at the list's top, which a wheel or a finger may have left.
    if (isOpen && _scroll.hasClients) _scroll.jumpTo(0);
    _isDetailsOpen.value = isOpen;
  }

  void _take(SourcesOffer offer) {
    if (_isOver) return;
    switch (offer) {
      case SourcesOffer.extensions:
        final navigator = ref.read(appNavigatorProvider);
        // After a failure they are here for scrapers without their password,
        // which is entered on Nuvio's page.
        final page = switch (ref.read(_view).empty?.cause) {
          SourcesEmptyCause.failed => SettingsPage.nuvio,
          _ => SettingsPage.extensions,
        };
        // It opens over the panel, which hears on the return who is on then.
        navigator.openSettings(page);
      case SourcesOffer.retry:
        _controller.refresh();
      case SourcesOffer.clearFilters:
        _search.clear();
        _controller.clearFilters();
      case SourcesOffer.byHand:
        unawaited(_searchByHand());
      case SourcesOffer.close:
        _close();
      case SourcesOffer.why:
        _showDetails(true);
        // To what it asked for, which a remote then reads down from.
        final first = ref.read(_view).details.finders.firstOrNull;
        _focusSoon(
          () => widget.surface == TitlePanelPlace.tv && first != null
              ? sourcesLineStop(first)
              : sourcesCopyStop,
        );
    }
  }

  // -- The focus --------------------------------------------------------------

  /// The stop that has the focus, while the focus shows and is in the panel.
  String? get _focused => focusShowsIn<_SourcesPanelState>(this)
      ? stopIdOf(FocusManager.instance.primaryFocus)
      : null;

  /// Puts the focus on the stop [of] names once the frame is drawn and the
  /// kit's recovery, which goes by the order of the stops alone, has acted.
  void _focusSoon(String? Function() of) => afterFrameFocus(() {
    final (engine, route) = (_engine, _routeKey);
    if (_isOver || engine == null || route == null || _focused == null) return;
    if (of() case final stop?) engine.focusStop(route, stop);
  }, requestFrame: true);

  /// What lay over the panel has gone: a site's check, which can open by itself,
  /// or a form. The stop that had the focus may have gone under it, and the kit
  /// looks after the route on top only. With nothing left that has it, the focus
  /// goes to the links, else to Verify, else to the first thing to do about it.
  void _onUncovered() => afterFrameFocus(() {
    final (engine, route) = (_engine, _routeKey);
    if (_isOver || engine == null || route == null || !focusShows) return;
    if (stopIdOf(FocusManager.instance.primaryFocus) != null) return;
    final SourcesView(:checks, :empty) = ref.read(_view);
    final stop =
        _firstOfList() ??
        siteCheckStops(
          _checksId,
          checks.rows,
          open: checks.isOpen,
        ).firstOrNull?.firstOrNull ??
        switch (empty?.offers.firstOrNull) {
          final offer? => _offerStop(offer),
          null => null,
        };
    if (stop != null) engine.focusStop(route, stop);
  }, requestFrame: true);

  /// The first stop of the list as it stands.
  String? _firstOfList() {
    final SourcesView(:sections, :isWaiting) = ref.read(_view);
    final first = sections.where((at) => at.rows.isNotEmpty).firstOrNull;
    return first == null
        ? isWaiting
              ? '$_listId.waiting'
              : null
        : '$_listId.${first.open == null ? first.rows.first.id : first.id}';
  }

  /// The first stop under [line]'s own in Details: the next Retry, a chip, a
  /// link or the first thing to do where there is none. Copy, over it, when
  /// there is nothing.
  String _under(SourcesFinder line) {
    final SourcesView(:details, :filters, :empty) = ref.read(_view);
    final next = details.finders
        .skipWhile((other) => other.id != line.id)
        .skip(1)
        .where((other) => other.canRetry)
        .firstOrNull;
    if (next != null) return sourcesLineStop(next);
    if (filters.firstOrNull case final chip?) {
      return '$_chipsId.${chip.name}';
    }
    final offer = empty?.offers.firstOrNull;
    return offer == null
        ? _firstOfList() ?? sourcesCopyStop
        : _offerStop(offer);
  }

  /// The box of site checks has gone: the focus goes from it to the links.
  void _onChecks(SourcesSiteChecks? was, SourcesSiteChecks now) {
    if (now.rows.isEmpty && (_focused?.startsWith('$_checksId.') ?? false)) {
      _focusSoon(_firstOfList);
    }
  }

  /// There is nothing to show, or something again: the focus goes from the
  /// links to the first thing to do about it, and from there to the links.
  void _onEmpty(SourcesEmpty? was, SourcesEmpty? now) {
    final focused = _focused;
    if (focused == null) return;
    final wasOffer =
        was?.offers.any((offer) => _offerStop(offer) == focused) ?? false;
    if (now == null) {
      if (wasOffer) _focusSoon(_firstOfList);
      return;
    }
    final isGone =
        focused.startsWith('$_listId.') ||
        wasOffer && !now.offers.any((offer) => _offerStop(offer) == focused);
    if (isGone && now.offers.isNotEmpty) {
      _focusSoon(() => _offerStop(now.offers.first));
    }
  }

  /// A keyboard that opened the panel and waits goes on to the first link. A
  /// TV's list has the focus from the start.
  void _onSections(List<SourceSection>? was, List<SourceSection> now) {
    if (_hadLinks || now.isEmpty) return;
    _hadLinks = true;
    if (widget.surface == TitlePanelPlace.tv ||
        _focused == null ||
        _engine?.keyDowns != _keys) {
      return;
    }
    _focusSoon(_firstOfList);
  }

  // -- The panel --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref
      ..listen<SourcesEmpty?>(_view.select((view) => view.empty), _onEmpty)
      ..listen(_view.select((view) => view.sections), _onSections)
      ..listen(_view.select((view) => view.checks), _onChecks)
      ..listen<SourceLink?>(_debrid.select((wait) => wait?.link), _onDebrid);
    watchSaving();
    final surface = widget.surface;
    final sizes = context.nf.sizes;
    final window = MediaQuery.sizeOf(context).height;
    final low = surface != TitlePanelPlace.tv && window < _low;
    // The kit's own room at the sides. The panel has its surface's whole width
    // and keeps clear of them itself: so a chip scrolls out at the surface's
    // edge, a row's focus ring is whole, and a finger at the very edge takes
    // hold of the list.
    final side = surface.paddingOf(sizes).start;
    return Consumer(
      builder: (context, ref, child) => PopScope(
        canPop: !ref.watch(_debrid.select((wait) => wait != null)),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onPopRefused();
        },
        child: child!,
      ),
      child: _panel(
        context,
        request,
        surface,
        side: side,
        window: window,
        low: low,
      ),
    );
  }

  Widget _panel(
    BuildContext context,
    SourcesRequest request,
    TitlePanelPlace surface, {
    required double side,
    required double window,
    required bool low,
  }) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _controller.hold(true),
      onPointerUp: (_) => _controller.hold(false),
      onPointerCancel: (_) => _controller.hold(false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: _searchFocus,
          builder: (context, _) => _Room(
            less: switch (surface) {
              TitlePanelPlace.sheet => low ? 0 : window * _sheetLess,
              // The kit's side sheet goes on behind a keyboard on the screen.
              TitlePanelPlace.side => MediaQuery.viewInsetsOf(context).bottom,
              TitlePanelPlace.tv => 0,
            },
            builder: (context, height) {
              final tight = _searchFocus.hasFocus && height < _tight;
              // A TV's keyboard lies over the app, which doesn't make room.
              final short =
                  tight ||
                  surface != TitlePanelPlace.tv &&
                      height < _short &&
                      View.of(context).viewInsets.bottom > 0;
              _onRoom(isShort: short);
              final isInHeader =
                  low &&
                  surface == TitlePanelPlace.sheet &&
                  MediaQuery.sizeOf(context).width >= _wide &&
                  !context.nf.typography.isLarge(
                    MediaQuery.textScalerOf(context),
                  );
              final button = SourcesStripButton(
                key: _stripButton,
                request: request,
                surface: surface,
                isDetailsOpen: _isDetailsOpen,
                onDetails: _toggleDetails,
                onCancel: _toCancel.guard(_cancelDebrid),
              );
              return FocusGroup(
                id: 'sources-panel',
                kind: FocusGroupKind.list,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!tight) ...[
                      SourcesPanelHeader(
                        request: request,
                        surface: surface,
                        download: _isForSaving ? null : downloads?.state,
                        firstOf: switch (downloads?.together?.count) {
                          final count? when count > 1 => count,
                          _ => null,
                        },
                        side: side,
                        first: isInHeader ? button : null,
                        onSearch: _toggleSearch,
                        onSearchByHand: () => unawaited(_searchByHand()),
                        onRefresh: _refresh,
                        onClose: _close,
                      ),
                      SourcesStrip(
                        request: request,
                        surface: surface,
                        isLow: low,
                        side: side,
                        button: isInHeader ? null : button,
                      ),
                    ],
                    Expanded(
                      key: const ValueKey('links'),
                      child: _links(side, low: low, short: short, tight: tight),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// The sections a low window was last given, and what [_plain] made of them:
  /// while a keyboard comes up each frame asks for them, and a list that is
  /// another one is laid out anew.
  (List<SourceSection>, List<SourceSection>)? _lastPlain;

  List<SourceSection> _plainOf(List<SourceSection> sections) {
    if (_lastPlain case (final of, final plain) when identical(of, sections)) {
      return plain;
    }
    final plain = _plain(sections);
    _lastPlain = (sections, plain);
    return plain;
  }

  /// The links with what scrolls over them. A [low] window has no room for the
  /// best link's caption and buttons: it is a row as the others, still the
  /// first, and all of it plays. A [short] one has room for the field and its
  /// names, a [tight] one for the field alone, with a count beside it.
  Widget _links(
    double side, {
    required bool low,
    required bool short,
    required bool tight,
  }) {
    final tv = widget.surface == TitlePanelPlace.tv;
    final foot = widget.surface.footIn(context);
    return Consumer(
      builder: (context, ref, _) {
        final (sections, isWaiting) = ref.watch(
          _view.select((view) => (view.sections, view.isWaiting)),
        );
        return ValueListenableBuilder(
          valueListenable: _isDetailsOpen,
          builder: (context, isDetailsOpen, _) => SourceList(
            id: _listId,
            sections: low ? _plainOf(sections) : sections,
            waiting: isWaiting,
            autofocus: tv,
            controller: _scroll,
            // At the top the room under the strip, in which a chip or a line
            // shows its focus.
            padding: EdgeInsets.fromLTRB(
              side,
              tight ? context.nf.spacing.s4 : context.nf.spacing.s12,
              side,
              foot,
            ),
            leading: [
              if (isDetailsOpen && !tight) SourceGround(child: _details),
              if (!short) _chips,
              SourcesSearchPart(
                key: _searchPart,
                request: widget.request,
                text: _search,
                focus: _searchFocus,
                hasNames: !tight,
                onChanged: _searchFor,
              ),
              if (!short) SourceGround(child: _checks),
              _empty,
            ],
            onPick: _pick,
            onDownload: downloads == null || _isForSaving ? null : _saveOf,
            picksSave: _isForSaving,
            onHeld: _controller.held,
            onToggleSection: _toggleSection,
          ),
        );
      },
    );
  }
}

/// [sections] with the best link as any other.
List<SourceSection> _plain(List<SourceSection> sections) => [
  for (final section in sections)
    section.tone == SourceSectionTone.topPick
        ? SourceSection(id: section.id, rows: section.rows)
        : section,
];

/// What [builder] makes of the height it has: the room there is, [less] so
/// much.
class _Room extends StatelessWidget {
  const _Room({required this.less, required this.builder});

  final double less;
  final Widget Function(BuildContext context, double height) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = math.max(0.0, constraints.maxHeight - less);
      // A side sheet's room is of one height: what is left free stays below.
      return Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: builder(context, height),
        ),
      );
    },
  );
}

/// The chips that narrow the list; nothing while there are none.
class _Chips extends ConsumerWidget {
  const _Chips({required this.request, required this.onToggle});

  final SourcesRequest request;
  final ValueChanged<SourceFilter> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(
      sourcesViewControllerProvider(request).select((view) => view.filters),
    );
    if (filters.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: context.nf.spacing.s12),
      child: SourceFilterStrip(
        id: _chipsId,
        filters: filters,
        filled: true,
        onToggle: onToggle,
      ),
    );
  }
}

/// The sites that hold links back, and Verify for those that need the person;
/// nothing while there are none.
class _Checks extends ConsumerWidget {
  const _Checks({
    required this.request,
    required this.onOpen,
    required this.onVerify,
    required this.onVerifyAll,
    required this.onUnsilence,
  });

  final SourcesRequest request;
  final ValueChanged<bool> onOpen;
  final ValueChanged<String> onVerify;
  final VoidCallback onVerifyAll;
  final ValueChanged<String> onUnsilence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checks = ref.watch(
      sourcesViewControllerProvider(request).select((view) => view.checks),
    );
    if (checks.rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: context.nf.spacing.s12),
      child: LayoutBuilder(
        builder: (context, constraints) => SiteChecksBox(
          groupId: _checksId,
          rows: checks.rows,
          open: checks.isOpen,
          names: checks.names,
          width: constraints.maxWidth,
          onOpen: onOpen,
          onVerify: onVerify,
          onVerifyAll: onVerifyAll,
          onUnsilence: onUnsilence,
        ),
      ),
    );
  }
}

/// Why there is nothing to show, and what a person can do about it.
class _Empty extends ConsumerWidget {
  const _Empty({required this.request, required this.onOffer});

  final SourcesRequest request;
  final ValueChanged<SourcesOffer> onOffer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final empty = ref.watch(
      sourcesViewControllerProvider(request).select((view) => view.empty),
    );
    if (empty == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    NfAction? action(int at) {
      final offer = empty.offers.elementAtOrNull(at);
      if (offer == null) return null;
      return NfAction(
        label: switch (offer) {
          SourcesOffer.extensions => l10n.extensions,
          SourcesOffer.retry => l10n.retry,
          SourcesOffer.clearFilters => l10n.sourcesClearFilters,
          SourcesOffer.why => l10n.sourcesWhy,
          SourcesOffer.byHand => l10n.sourcesByHand,
          SourcesOffer.close => l10n.close,
        },
        icon: switch (offer) {
          SourcesOffer.extensions => NfIcons.puzzle,
          SourcesOffer.retry => NfIcons.refresh,
          SourcesOffer.clearFilters => NfIcons.filter,
          SourcesOffer.why => NfIcons.info,
          SourcesOffer.byHand => NfIcons.searchByHand,
          SourcesOffer.close => NfIcons.close,
        },
        onPressed: () => onOffer(offer),
        stopId: _offerStop(offer),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.nf.spacing.s24),
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: NfEmptyState(
            live: true,
            icon: switch (empty.cause) {
              SourcesEmptyCause.filtered => NfIcons.filter,
              SourcesEmptyCause.noneOn => NfIcons.puzzle,
              SourcesEmptyCause.failed => NfIcons.cloudOff,
              SourcesEmptyCause.noneToSave => NfIcons.download,
              SourcesEmptyCause.noId ||
              SourcesEmptyCause.notHandled ||
              SourcesEmptyCause.nothingFound => NfIcons.search,
            },
            title: empty.text,
            body: empty.hint,
            primary: action(0),
            secondary: action(1),
            error: empty.cause == SourcesEmptyCause.failed,
            claimFocus: false,
            room: constraints.maxWidth,
          ),
        ),
      ),
    );
  }
}
