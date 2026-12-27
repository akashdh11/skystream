import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart'
    show SettingsBodyLink, SettingsBodyPart, SettingsBodyPlace;
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show AsksForSignIn;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_card.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart';
import 'package:skystream/features/extensions/presentation/hub_page.dart';
import 'package:skystream/features/extensions/presentation/hub_place.dart';
import 'package:skystream/features/extensions/presentation/hub_results.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/repository_page.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The extension pages of one system, as Settings shows them: the hub, or the
/// page that is open in its place; and where there is room for both, the
/// repositories with what is open beside them (owner, 26 December 2026).
///
/// **Beside each other** each half is a card that scrolls by itself. What is open
/// is what the person chose; until then it is all that is installed, or the first
/// repository where nothing is. That stays while the page does, whatever is
/// installed or comes in: it goes only when it has nothing left to show. A search
/// of the whole hub takes its place for as long as it lasts.
///
/// Settings says whether there is room ([standBeside]), which page is open, and
/// has the header. Its buttons come here (`hubHead`), and so do `/` and Ctrl+F
/// (⌘F), which go to the search of the repositories' names from their half and
/// to the hub's from anywhere else.
class ExtensionPages extends ConsumerStatefulWidget {
  const ExtensionPages({super.key, required this.hub});

  final HubSystem hub;

  /// Whether [room], from side to side, is enough for both halves: the list, and
  /// beside it an extension's row with its words and its button.
  static bool standBeside(double room) => room >= 760;

  /// How wide the list is in so much [room]. What is open has the rest.
  static double listIn(double room) => room >= 1200 ? 320 : 272;

  /// Between the two.
  static const double gap = 16;

  @override
  ConsumerState<ExtensionPages> createState() => HubPagesState();
}

/// What the header's buttons reach (`SettingsBodyPlace.link`).
class HubPagesState extends ConsumerState<ExtensionPages>
    with AsksForSignIn
    implements HubPages {
  HubSystem get hub => widget.hub;

  /// What is open, a page's token or the search, and its key: each has a State of
  /// its own.
  ({String what, GlobalKey key})? _open;

  GlobalKey _keyOf(String what) {
    final open = _open;
    if (open != null && open.what == what) return open.key;
    final key = GlobalKey(debugLabel: 'hub $what');
    _open = (what: what, key: key);
    return key;
  }

  /// The hub's own page, whichever half it is.
  final GlobalKey _hub = GlobalKey(debugLabel: 'hub');

  /// Whether the person searches the whole hub, beside its repositories or, in a
  /// window that became too narrow for both, under the page that is open.
  bool get _isSearching => _searches;
  set _isSearching(bool value) {
    _searches = value;
    PageStorage.maybeOf(context)
        ?.writeState(context, value, identifier: _searchesKept);
  }

  /// It is kept where Settings keeps what the page is scrolled to: with something
  /// open, the page is another one in a window that is too narrow for both.
  late bool _searches =
      PageStorage.maybeOf(context)
              ?.readState(context, identifier: _searchesKept)
          as bool? ??
      false;

  String get _searchesKept => 'settings-${hub.system.name}.searches';

  /// Whether the halves stood beside each other when this was last built.
  bool _wasBeside = false;

  /// What stands beside the repositories by itself, until the person opens
  /// something.
  String? _byItself;

  SettingsBodyLink? _link;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final link = SettingsBodyPlace.of(context).link;
    if (identical(link, _link)) return;
    _link?.detach(this);
    _link = link?..attach(this);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _link?.detach(this);
    super.dispose();
  }

  // What the header asks for.

  HubListPage? get _hubPage => _hub.currentState as HubListPage?;

  /// The page that is open, in the hub's place or beside it.
  HubListPage? get _openPage => _open?.key.currentState as HubListPage?;

  void search() {
    if (SettingsBodyPlace.of(context).isBeside) {
      if (_openPage case HubListPage<HubResults>()) {
        return endSearch(returns: true);
      }
      setState(() => _isSearching = true);
    } else {
      (_openPage ?? _hubPage)?.toggleSearch();
    }
  }

  void add() {
    if (_hubPage case final page?) {
      unawaited(page.addRepository(page.context));
    }
  }

  void options(BuildContext button) {
    if (_openPage case final RepositoryOptions page) {
      unawaited(page.showOptions(button));
    }
  }

  // What the pages ask for.

  @override
  void open(String token) {
    final place = SettingsBodyPlace.of(context);
    // In the place of what was found it is come back from, and beside it not.
    if (place.isBeside) {
      endSearch();
    } else {
      _isSearching = false;
    }
    if (place.page != token) place.open(token);
  }

  @override
  void close(String token, {String? beside}) {
    final place = SettingsBodyPlace.of(context);
    if (place.page == token) {
      place.close?.call();
    } else if (_byItself == token && mounted) {
      setState(() => _byItself = null);
    }
    if (!place.isBeside || beside == null || !focusShows) return;
    // The focus went with the page: it goes on in the list.
    afterFrameFocus(() {
      final page = _hubPage;
      if (mounted && page != null) page.focusStop(page.stopOfRow(beside));
    }, requestFrame: true);
  }

  @override
  void endSearch({bool returns = false}) {
    final controller = ref.read(hubControllerProvider(hub).notifier);
    if (ref.read(hubControllerProvider(hub)).query.isNotEmpty) {
      controller.search('');
    }
    if (_isSearching && mounted) setState(() => _isSearching = false);
    if (!returns || !focusShows) return;
    // The field went with it: back to the button that opened it.
    afterFrameFocus(() {
      if (mounted) _hubPage?.focusStop('settings-${hub.system.name}.find');
    }, requestFrame: true);
  }

  bool _onKey(KeyEvent event) {
    if (!mounted || !HubListPage.asksToSearch(event)) return false;
    final page = _hubPage;
    if (page == null || page.half != HubHalf.list || !page.isOnShow) {
      return false;
    }
    if (page.hasFocus && page.canSearch) {
      page.toSearch();
    } else if (_openPage case final HubListPage<HubResults> found) {
      found.toSearch();
    } else {
      setState(() => _isSearching = true);
    }
    return true;
  }

  /// Tells a screen reader that a check began and what came of it, not each list
  /// in between. The words stand in the header, beside the page's name; a TV has
  /// them on the page (`HubStatusLine`).
  void _tell(HubStatus? before, HubStatus? now) {
    final ran = _runs(before), runs = _runs(now);
    if (ran == runs ||
        now == null ||
        ref.read(deviceFactsProvider).isTv ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    if (runs) {
      // It may be over before a reader gets to it.
      return NfLive.say(
        context,
        l10n.extHubChecking,
        holds: () =>
            mounted && _runs(ref.read(hubControllerProvider(hub)).status),
      );
    }
    final said = HubTexts.of(
      l10n,
      hub,
    ).status(now, ref.read(hubMinuteProvider));
    NfLive.say(context, [said.text, ?said.when].join(' · '));
  }

  static bool _runs(HubStatus? status) =>
      status is HubChecking || status is HubUpdating;

  // The page.

  @override
  Widget build(BuildContext context) {
    ref.listen(
      hubControllerProvider(hub).select((state) => state.status),
      (before, now) => _tell(before, now),
    );
    // The rows and the line over them say it (`HubFacts.wantsSignIn`).
    isSignInWanted(
      hasFailed: ref.watch(
        hubControllerProvider(hub).select((state) => state.mayWantSignIn),
      ),
      onSignedIn: () =>
          unawaited(ref.read(hubControllerProvider(hub).notifier).check()),
    );
    final SettingsBodyPlace(:page, :isBeside) = SettingsBodyPlace.of(context);
    if (!isBeside) {
      _wasBeside = false;
      return HubPlace(
        pages: this,
        child: page == null
            ? ExtensionHubPage(key: _hub, hub: hub)
            : _repository(page),
      );
    }
    final (:isAlone, :isReading, :first, :isTyped) = ref.watch(
      hubControllerProvider(hub).select(_lookOf),
    );
    if (page != null) {
      _byItself = null;
    } else if (!isReading || first != null) {
      _byItself = _stillThere(_byItself) ?? first;
    }
    // Nothing to choose from: an invitation to add one, or what went wrong.
    if (isAlone) {
      return HubPlace(
        pages: this,
        child: ExtensionHubPage(key: _hub, hub: hub),
      );
    }
    // It stays when what is typed goes, letter by letter, and as the window was
    // too narrow for a while; not over a page that was opened from it there.
    final isTypedHere = isTyped && page == null;
    final isSearching = _isSearching =
        isTypedHere || _isSearching && (isTyped || _wasBeside);
    _wasBeside = true;
    final open = page ?? _byItself;
    final shown = isSearching ? HubResults.part : open ?? '';
    final sides = ShellInsets.sidesOf(context);
    final spacing = context.nf.spacing;
    final name = 'settings-${hub.system.name}';
    return LayoutBuilder(
      builder: (context, constraints) {
        final aside = spacing.gutter;
        final room = constraints.maxWidth - sides.start - sides.end - 2 * aside;
        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: sides.start + aside,
            end: sides.end + aside,
            // Clear of the line under the page's name.
            top: spacing.s12,
            bottom:
                spacing.s24 +
                math.max(
                  ShellInsets.of(context).bottom,
                  MediaQuery.viewPaddingOf(context).bottom,
                ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: ExtensionPages.listIn(room),
                child: FocusGroup(
                  id: '$name.list',
                  kind: FocusGroupKind.list,
                  order: 0,
                  child: HubPlace(
                    pages: this,
                    half: HubHalf.list,
                    openToken: isSearching ? null : open,
                    child: ExtensionHubPage(key: _hub, hub: hub),
                  ),
                ),
              ),
              const SizedBox(width: ExtensionPages.gap),
              Expanded(
                child: SettingsBodyPart(
                  child: _Open(
                    key: ValueKey<String>(shown),
                    group: '$name-$shown',
                    list: '$name.list',
                    child: HubPlace(
                      pages: this,
                      half: HubHalf.open,
                      isAskedFor: page != null,
                      child: isSearching
                          ? HubResults(key: _keyOf(shown), hub: hub)
                          : open == null
                          ? const HubCard(child: SizedBox.expand())
                          : HubCard(child: _repository(open)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _repository(String token) =>
      RepositoryPage(key: _keyOf(token), hub: hub, token: token);

  /// What the halves stand by.
  static ({bool isAlone, bool isReading, String? first, bool isTyped}) _lookOf(
    HubState state,
  ) {
    final rows = state.hub;
    return (
      isAlone: state.hasFailed || rows.isFirstRun,
      isReading: rows.isReading,
      first: rows.installed > 0
          ? RepositoryPage.installed
          : rows.firstRepository,
      isTyped: state.query.isNotEmpty,
    );
  }

  /// [token], if it still has something to show.
  String? _stillThere(String? token) =>
      token == null ||
          token == RepositoryPage.installed ||
          ref.read(hubControllerProvider(hub)).hub.hasRepository(token)
      ? token
      : null;
}

/// The half with what is open: its own group for the arrows, by the name that
/// Settings goes to as something is opened with a key.
///
/// The start direction goes back to the [list] beside it, by its own word: a row
/// of extensions is a group too, and Settings would take that press for its list
/// of sections.
class _Open extends StatelessWidget {
  const _Open({
    super.key,
    required this.group,
    required this.list,
    required this.child,
  });

  /// This half, and the half with the repositories.
  final String group, list;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final toList = switch (Directionality.of(context)) {
      TextDirection.ltr => TraversalDirection.left,
      TextDirection.rtl => TraversalDirection.right,
    };
    return FocusGroup(
      id: group,
      kind: FocusGroupKind.list,
      order: 1,
      onEdge: (direction) =>
          direction == toList && FocusEngine.of(context).requestEntry(list),
      child: child,
    );
  }
}
