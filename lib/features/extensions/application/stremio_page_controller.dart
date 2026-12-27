import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, mapEquals, protected;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, asciiAddressOf, publicHostOf;
import 'package:sky_data/sky_data.dart' show ExtensionIds, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_attention.dart'
    show extensionAttentionProvider;
import 'package:skystream/common/extensions/extension_pass.dart';
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/common/extensions/extension_updates.dart'
    show extensionPassProvider, extensionUpdatesProvider;
import 'package:skystream/common/extensions/extension_waits.dart'
    show hubChecksOf;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/net/offline_probe.dart'
    show offlineProbeProvider;
import 'package:skystream/common/net/wifi_sign_in.dart' show wifiSignInProvider;
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/features/extensions/application/repository_host.dart'
    show repositoryHostOf;
import 'package:skystream/features/extensions/application/stremio_page_state.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show signInFault;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

part 'stremio_page_controller.g.dart';

/// What came of an add-on that the person had added: [outcome], and what is only
/// Stremio's. [replaced] says that it took another setup's place (6G-R9), and
/// [needsSetup] that it answers nothing yet (6G-R10). [onlyBrowses] says that all
/// it brings are catalogs, which are on Explore.
typedef StremioAdded = ({
  AddOutcome outcome,
  bool replaced,
  bool needsSetup,
  bool onlyBrowses,
});

/// What Stremio's page is about (plan 6G, §4): the person's add-ons in their
/// order, Stremio's directory, and one search over both.
///
/// What every system's hub has, the checks, the status line, the day's check and
/// the switch of an add-on, is `hubControllerProvider(HubSystem.stremio)`'s; the
/// page has both.
///
/// ## The directory
///
/// Nobody asks for it while the page is only drawn beside a focused list: it is
/// loaded once the person is there ([choose]), and again by [refresh] and
/// [askDirectory] (6G-R13).
///
/// ## A visit
///
/// What stands in Discover stays where it is while the person is here: an entry
/// they add says so in its place. An add-on they remove stands on in its row and
/// can be added again, with its place in the history and the downloads
/// (6G-R8): that is kept here, in memory, until the page has gone.
///
/// **No address is in what this says or logs.** The rows' ids and the
/// directory's entries hold them, for the calls alone.
@riverpod
class StremioPageController extends _$StremioPageController {
  /// How long the search waits after a key for the next one.
  static const Duration _searchWait = Duration(milliseconds: 150);

  static const ExtensionSystem _system = ExtensionSystem.stremio;

  final HubSearcher _searcher = HubSearcher();
  Timer? _searching;
  String _typed = '';
  StremioFinds? _finds;
  StremioTab _tab = StremioTab.addons;

  /// The kind Discover is narrowed to, and what that leaves of which entries.
  String? _kind;
  ({
    String kind,
    List<StremioCommunityAddon> of,
    List<StremioCommunityAddon> left,
  })?
  _narrowed;
  List<String> _kinds = const [];

  ShelfView? _shelf;
  Map<String, HubCheck> _checks = const {};
  HubSites _sites = HubSites(const {});

  /// The token of the add-on that is being asked by itself.
  String? _asked;

  /// Those that the person has asked by itself, until they hear of it: while the
  /// day's check runs, theirs joins that one.
  final Set<String> _checked = {};

  /// What the person has switched, until the shelf says it too, each with the
  /// number of its press: one that fails takes nothing of a later one back.
  final Map<String, ({bool on, int press})> _switched = {};
  int _presses = 0;

  /// The order the person has put the add-ons in, by their tokens, until the shelf
  /// has it too; null for the shelf's.
  List<String>? _order;

  /// How many moves are on their way to the store, and whether the shelf has said
  /// another order since the last came there: that view was being read as it did.
  int _moves = 0;
  bool _isOrderOld = false;

  /// Whether one of those moves failed: once the last of them has ended the shelf's
  /// order counts again, with its next view if that one was stored.
  bool _isOrderWrong = false;

  /// The add-ons with which something is being done.
  final Set<String> _busy = {};

  /// What is being removed, by its token, and where it stands: the shelf can let
  /// go of it before the removal has ended, and its row mustn't blink.
  final Map<String, ({StremioAddonRow row, int at})> _leaving = {};

  /// What was removed in this visit, by its token.
  final Map<String, _Gone> _gone = {};

  /// How many pages of this stand, whether the visit goes on, and whether the
  /// person is on a page.
  int _pages = 0;
  bool _isVisited = false, _isChosen = false;

  StremioDirectory? _directory;
  List<StremioCommunityAddon> _entries = const [];
  Map<String, String> _added = const {};

  /// What was added from Discover in this visit, as [_added]: the runtime hears of
  /// it a moment later, and its row must not say "Install" until then.
  final Map<String, String> _installed = {};
  Map<String, HubWork> _works = const {};

  /// The call for the directory, while one runs.
  CallScope? _asking;

  /// The last rows, whose parts are used again.
  StremioRows _rows = const StremioRows();

  @override
  StremioPageState build() {
    final shelf = ref.listen(extensionShelfProvider(_system), (_, next) {
      _shelfSays(next.value);
      _registered();
    });
    final pass = ref.listen(extensionPassProvider(_system), (_, next) {
      _passSays(next);
      _tell();
    });
    ref
      ..listen(_helps, (_, _) => _tell())
      ..listen(wifiSignInProvider, (_, _) => _tell());
    final checks = ref.read(hostChecksProvider).changes.listen((_) {
      final before = _checks;
      _readSites();
      // Each request that meets a check tells of it again, dozens in a search.
      if (!mapEquals(before, _checks)) _tell();
    });
    StreamSubscription<void>? registry;
    ref.listen(stremioRuntimeProvider, (_, runtime) {
      unawaited(registry?.cancel());
      registry = runtime.registryChanged.listen((_) => _registered());
    }, fireImmediately: true);
    _keepForAWhile();
    ref.onDispose(() {
      _searching?.cancel();
      _searcher.stop();
      _asking?.cancel();
      _gone.clear();
      unawaited(checks.cancel());
      unawaited(registry?.cancel());
    });
    _passSays(pass.read());
    _shelfSays(shelf.read().value);
    return _made();
  }

  static final _helps = storedPrefProvider(PrefKeys.stremioCinemetaHelps);

  /// Keeps this for [kShelfKept] after its last page has gone, as the hub's
  /// controller is kept: whoever comes back finds the search and Discover as they
  /// were.
  void _keepForAWhile() {
    var kept = ref.keepAlive();
    Timer? freeing;
    ref
      ..onCancel(() {
        freeing?.cancel();
        freeing = Timer(kShelfKept, () => kept.close());
      })
      ..onResume(() {
        freeing?.cancel();
        // Riverpod gives no link inside a life-cycle.
        scheduleMicrotask(() {
          if (!ref.mounted) return;
          final before = kept;
          kept = ref.keepAlive();
          before.close();
        });
      })
      ..onDispose(() => freeing?.cancel());
  }

  // What stands on the page.

  StremioPageState _made() => StremioPageState(
    rows: _rows = _rowsNow(),
    tab: _tab,
    works: _works,
    query: _typed,
  );

  void _tell() {
    if (ref.mounted) state = _made();
  }

  /// The shelf's add-ons, in the order that the person has put them in.
  List<ShelfRepository>? _shelved() {
    // Before it is read, what is known of it already.
    final shown =
        _shelf ??
        ref.read(extensionAttentionProvider.notifier).shelfAhead(_system);
    final shelf = shown?.repositories, order = _order;
    if (shelf == null || order == null) return shelf;
    final there = {for (final one in shelf) one.token: one};
    return [for (final token in order) ?there.remove(token), ...there.values];
  }

  StremioRows _rowsNow() {
    final shelf = _shelved();
    final helps = ref.read(_helps);
    final before = {for (final one in _rows.addons) one.token: one};
    final addons = [
      for (final one in shelf ?? const <ShelfRepository>[])
        if (!_gone.containsKey(one.token))
          StremioAddonRow.of(
            one,
            sites: _sites,
            cinemetaHelps: helps,
            switchedTo: _switched[one.token]?.on,
            isAsked: _asked == one.token || _checked.contains(one.token),
            isBusy: _busy.contains(one.token),
            wantsSignIn: ref.read(wifiSignInProvider),
          ),
    ];
    // Each where it stood, the first one first.
    final there = {for (final one in addons) one.token};
    final gone = [
      for (final (:row, :at) in _leaving.values)
        if (!there.contains(row.token) && !_gone.containsKey(row.token))
          (row: row, at: at),
      for (final _Gone(:row, :at) in _gone.values)
        (row: row.gone(isBusy: _busy.contains(row.token)), at: at),
    ]..sort((a, b) => a.at - b.at);
    for (final (:row, :at) in gone) {
      addons.insert(at.clamp(0, addons.length), row);
    }
    final rows = StremioRows(
      addons: [
        for (final one in addons)
          before[one.token] == one ? before[one.token]! : one,
      ],
      isReading: shelf == null,
      directory: _directoryNow,
      entries: _entries,
      added: _added,
      finds: _finds,
      kinds: _kinds,
      kind: _isOffered(_kind) ? _kind : null,
      narrowed: _narrow(_finds?.entries ?? _entries),
    );
    return rows == _rows ? _rows : rows;
  }

  /// [_directory], and that the Wi-Fi wants a sign-in in its place where that may
  /// be why it didn't come.
  StremioDirectory? get _directoryNow => switch (_directory) {
    StremioDirectoryFailed(:final fault)
        when ref.read(wifiSignInProvider) && mayWantSignIn(fault) =>
      _directoryBehindSignIn,
    final directory => directory,
  };

  static final StremioDirectory _directoryBehindSignIn = StremioDirectoryFailed(
    signInFault,
  );

  /// Whether Discover can be narrowed to [kind] now. The one that a person chose
  /// lasts as their search does, and counts again once the list is there again.
  bool _isOffered(String? kind) =>
      _kinds.any((type) => stremioKindOf(type) == kind);

  /// What is of the chosen kind in [entries]: the same list as long as they are
  /// the same, for each row asks for its own in it.
  List<StremioCommunityAddon>? _narrow(List<StremioCommunityAddon> entries) {
    final kind = _kind;
    if (kind == null || !_isOffered(kind)) return null;
    if (_narrowed case (kind: final was, :final of, :final left)
        when was == kind && identical(of, entries)) {
      return left;
    }
    final left = List<StremioCommunityAddon>.unmodifiable([
      for (final one in entries)
        if (one.item.types.any((type) => stremioKindOf(type) == kind)) one,
    ]);
    _narrowed = (kind: kind, of: entries, left: left);
    return left;
  }

  // What others say.

  void _shelfSays(ShelfView? shelf) {
    if (shelf == null) return;
    _shelf = shelf;
    _readSites();
    final all = shelf.repositories;
    if (all == null) return;
    final there = {for (final one in all) one.token: one.enabled};
    _switched.removeWhere((token, one) => (there[token] ?? one.on) == one.on);
    if (_order case final order?) {
      final isThere = listEquals(
        [
          for (final one in all)
            if (order.contains(one.token)) one.token,
        ],
        [
          for (final token in order)
            if (there.containsKey(token)) token,
        ],
      );
      if (isThere || _isOrderOld) {
        _order = null;
      } else {
        _isOrderOld = _moves == 0;
      }
    }
    // A view that was being read as it went has it still. One that comes after a
    // view without it says that it was added again, here or elsewhere.
    _gone.removeWhere((token, one) {
      if (there.containsKey(token)) return one.isSeen;
      one.isSeen = true;
      return false;
    });
  }

  void _passSays(ExtensionPassState pass) => _asked = switch (pass.run?.only) {
    final url? => shelfTokenOf(url),
    null => null,
  };

  void _readSites() {
    final all = ref.read(hostChecksProvider).since(_appStart);
    _checks = hubChecksOf(
      all,
      registered: () => const [],
      addOns: [
        for (final one in _shelf?.repositories ?? const <ShelfRepository>[])
          ExtensionIds.stremio(one.url),
      ],
    );
    _sites = HubSites(_checks);
  }

  static final DateTime _appStart = DateTime.fromMillisecondsSinceEpoch(0);

  /// The person's add-ons are others now, or others are known.
  void _registered() {
    if (!ref.mounted) return;
    _sortDirectory();
    _tell();
    if (_typed.isNotEmpty) unawaited(_find());
  }

  /// Shows the part [tab] of the page. It is kept as the search is, for whoever
  /// comes back.
  void show(StremioTab tab) {
    if (_tab == tab) return;
    _tab = tab;
    _tell();
  }

  /// Narrows Discover to what brings titles of [kind] ([stremioKindOf]); null for
  /// everything.
  void narrow(String? kind) {
    if (_kind == kind) return;
    _kind = kind;
    _tell();
  }

  // The visit.

  /// A page of this stands.
  void opened() {
    _pages++;
    _isVisited = true;
  }

  /// Whether one does: its rows say then what came of a work, and else a toast.
  bool hasPage() => _pages > 0;

  /// Whether the person's visit goes on: also while a window turns, and one page
  /// has gone and the next isn't there yet.
  bool isVisited() => _isVisited;

  /// A page of this is going. Whether the person leaves with it is said once
  /// another could stand in its place: [left].
  void goes() => _pages--;

  /// A page has gone ([goes]), and what could take its place is there. This may
  /// have ended meanwhile.
  void left() {
    if (_pages > 0 || !ref.mounted) return;
    _isVisited = _isChosen = false;
    _gone.clear();
    _works = const {};
    _entries = const [];
    _kinds = const [];
    _added = const {};
    _installed.clear();
    _registered();
  }

  /// The person is on this page now: it is the place, or they pressed inside it.
  void choose() {
    if (_isChosen) return;
    _isChosen = true;
    // The page may be told of it while it builds.
    scheduleMicrotask(() {
      if (!ref.mounted || !_isChosen) return;
      if (_directory is! StremioDirectoryList) unawaited(askDirectory());
    });
  }

  // Discover.

  bool get _isSafeStart => ref.read(safeStartDecisionProvider).skipExtensions;

  /// Asks for the directory; with [refresh] also when it is there already. While
  /// it is asked, what stands there stays, and a call that runs answers both.
  Future<void> askDirectory({bool refresh = false}) async {
    if (_isSafeStart || _asking != null) return;
    final scope = _asking = CallScope();
    // Its rows stand still again where an end stood.
    if (_directory is! StremioDirectoryList) {
      _directory = null;
      _tell();
    }
    final asked = ref.read(stremioRuntimeProvider);
    StremioDirectory? now;
    try {
      now = await load(scope, refresh: refresh);
    } on ExtensionCancelled {
      // The page has gone, or the runtime.
    } finally {
      if (identical(_asking, scope)) _asking = null;
    }
    if (!ref.mounted) return;
    if (now == null) {
      // The runtime was built anew under the call, as it is once the device's
      // memory is known: nobody else would ask the new one.
      if (scope.isCancelled ||
          !_isChosen ||
          identical(ref.read(stremioRuntimeProvider), asked)) {
        return;
      }
      return askDirectory(refresh: refresh);
    }
    // A list that is there is worth more than why the next one didn't come.
    if (_directory is StremioDirectoryList && now is! StremioDirectoryList) {
      return;
    }
    _directory = now;
    _entries = const [];
    _sortDirectory();
    _tell();
    if (_typed.isNotEmpty) unawaited(_find());
  }

  /// Asks Stremio for its directory. A stand-in answers in its place.
  @protected
  Future<StremioDirectory> load(CallScope scope, {required bool refresh}) => ref
      .read(stremioRuntimeProvider)
      .communityAddons(
        scope: scope,
        refresh: refresh,
        isOffline: ref.read(offlineProbeProvider).isOffline,
      );

  /// "Check for updates" asks for the directory anew as well.
  void refresh() {
    if (_isChosen) unawaited(askDirectory(refresh: true));
  }

  /// The two starters while they are missing, then what the directory lists and
  /// isn't there. It is sorted once for a visit; later only what was added since
  /// is marked in its place.
  void _sortDirectory() {
    if (_shelf?.repositories == null || _isSafeStart) return;
    final have = ref.read(stremioRuntimeProvider).addons;
    // The runtime hears of the add-ons a moment after the shelf.
    if (have.isEmpty && _shelf!.repositories!.isNotEmpty) return;
    if (_entries.isEmpty) {
      final listed = switch (_directory) {
        final StremioDirectoryList list => list.addons,
        _ => const <StremioCommunityAddon>[],
      };
      // A manifest says itself what its id is: the app's own two are known by
      // their addresses alone, which their rows' ids are, and what claims to be
      // one of them elsewhere isn't offered.
      _entries = List.unmodifiable(
        StremioDirectoryList([
          for (final starter in _starters)
            listed.firstWhere(
              (one) => one.item.id == starter.item.id,
              orElse: () => starter,
            ),
          for (final one in listed)
            if (one.item.builtIn == null) one,
        ]).without(have),
      );
      _kinds = stremioKindsOf(_entries);
      // Others are listed now, and none may be of that kind.
      if (_directory is StremioDirectoryList && !_isOffered(_kind)) {
        _kind = null;
      }
    }
    final there = StremioDirectoryList(_entries).among(have);
    // What the runtime has it tells itself from now on, also that it went.
    for (final one in there.keys) {
      _installed.remove(one.item.token);
    }
    _added = {
      for (final one in _entries)
        one.item.token: ?switch (there[one]) {
          final own? => shelfTokenOf(own.manifestUrl),
          null => _installed[one.item.token],
        },
    };
  }

  static final List<StremioCommunityAddon> _starters = [
    for (final one in [StremioBuiltIns.cinemeta, StremioBuiltIns.openSubtitles])
      StremioCommunityAddon.of(one),
  ];

  // The search.

  /// Looks for [typed] in both lists, [_searchWait] after the last key. Nothing to
  /// look for brings the whole page back at once.
  void search(String typed) {
    _typed = typed;
    _searching?.cancel();
    if (hubQueryOf(typed).isEmpty) {
      _searcher.stop();
      _finds = null;
      return _tell();
    }
    _tell();
    _searching = Timer(_searchWait, () => unawaited(_find()));
  }

  static const String _mine = 'mine', _found = 'found';

  Future<void> _find() async {
    if (_shelf?.repositories == null || _searching?.isActive == true) return;
    final entries = _entries;
    final addons = {
      for (final one in _rows.addons)
        if (one.item case final item?) item.token: one.token,
    };
    ShelfRepository list(String token, List<ShelfItem> items) =>
        ShelfRepository(
          token: token,
          url: '',
          kind: '',
          position: 0,
          enabled: true,
          items: items,
        );
    final found = await _searcher.find(
      ShelfView(
        installed: const [],
        repositories: [
          list(_mine, [for (final one in _rows.addons) ?one.item]),
          list(_found, [for (final one in entries) one.item]),
        ],
      ),
      _typed,
    );
    if (found == null || !ref.mounted || hubQueryOf(_typed) != found.query) {
      return;
    }
    // Discover is another by now, and is looked through again.
    if (!identical(entries, _entries)) return _find();
    final byId = {for (final one in entries) one.item.id: one};
    _finds = StremioFinds(
      query: found.query,
      addons: {
        for (final one in found.listed)
          if (one.repository == _mine)
            ?addons[one.key.substring(_mine.length + 1)],
      },
      entries: [
        for (final one in found.listed)
          if (one.repository == _found) ?byId[one.id],
      ],
    );
    _tell();
  }

  // What the person does.

  CatalogAddons get _catalog =>
      ref
              .read(extensionCatalogsProvider)
              .firstWhere((catalog) => catalog.system == _system)
          as CatalogAddons;

  /// The address of the add-on with the token [token], for a call that takes one.
  /// It can hold a key: it is never shown nor logged.
  String? urlOf(String token) {
    for (final one in _shelf?.repositories ?? const <ShelfRepository>[]) {
      if (one.token == token) return one.url;
    }
    return null;
  }

  /// Where the add-on [token] is set up, on its website; null when it has no such
  /// page. **It can hold a key.**
  Uri? configureOf(String token) => switch (urlOf(token)) {
    final url? => StremioAddress.configureOf(url),
    null => null,
  };

  /// Switches the add-on of [row] [on] or off. Its switch shows that at once, and
  /// the shelf a moment later. What went wrong, or null.
  Future<CatalogError?> setEnabled(
    StremioAddonRow row, {
    required bool on,
  }) async {
    final press = ++_presses;
    _switched[row.token] = (on: on, press: press);
    _tell();
    try {
      await _catalog.setEnabled(row.id, on);
      return null;
    } on Object catch (error) {
      _switched.removeWhere((_, one) => one.press == press);
      _tell();
      return _errorOf(error);
    }
  }

  /// Moves the add-on [token] by so many places among those that are there, up for
  /// less than 0. The rows stand so at once. It gives its place then, from 1, which
  /// is null when it isn't there any more; or what went wrong, and the rows stand
  /// as they stood.
  Future<({({int place, int of})? at, CatalogError? error})> move(
    String token, {
    required int by,
  }) async {
    final url = urlOf(token);
    if (url == null || by == 0 || _leaving.containsKey(token)) {
      return (at: null, error: null);
    }
    var stored = by;
    if (_rows.placeOf(token) case final at?) {
      // What is being removed is out of the store before this gets there.
      int among(StremioRows rows) => [
        for (final one in rows.addons)
          if (!one.isGone && !_leaving.containsKey(one.token)) one.token,
      ].indexOf(token);
      final now = _rows.withAt(token, at.place + by);
      stored = among(now) - among(_rows);
      _order = [
        for (final one in now.addons)
          if (!one.isGone) one.token,
      ];
      _isOrderOld = false;
      _tell();
      if (stored == 0) return (at: _rows.placeOf(token), error: null);
    }
    _moves++;
    var isStored = false;
    try {
      final at = await _catalog.move(url, by: stored);
      isStored = true;
      return (at: at, error: null);
    } on Object catch (error) {
      _isOrderWrong = true;
      return (at: null, error: _errorOf(error));
    } finally {
      _moves--;
      if (_moves == 0 && _isOrderWrong) {
        _isOrderWrong = false;
        if (isStored) {
          // The shelf says in a moment how the rows stand with this one.
          _isOrderOld = true;
        } else {
          _order = null;
          _tell();
        }
      }
    }
  }

  /// Asks the add-on [token] alone how it is.
  Future<void> check(String token) async {
    final url = urlOf(token);
    if (url == null || _isSafeStart || !_checked.add(token)) return;
    _tell();
    await ref
        .read(extensionUpdatesProvider)
        .checkForUpdates(_system, only: url);
    _checked.remove(token);
    _tell();
  }

  /// Shows the person the site's check that the add-on [token] met, unless they
  /// leave the page before it comes, and asks the add-on again once it is passed.
  Future<void> verify(String token) async {
    final note = _rows.addon(token)?.note;
    if (note is! StremioAtSite) return;
    final isPassed = await ref
        .read(hostChecksProvider)
        .verify(note.at.host, stillWanted: isVisited);
    if (isPassed && ref.mounted) await check(token);
  }

  /// Removes the add-on [token] and forgets its address, in the history and in the
  /// downloads too (6G-R8). Its row stands on for the visit. What went wrong, or
  /// null.
  Future<CatalogError?> remove(String token) async {
    final url = urlOf(token);
    final at = _rows.addons.indexWhere((one) => one.token == token);
    if (url == null || at < 0 || !_busy.add(token)) return null;
    _tell();
    final row = _rows.addons[at];
    _leaving[token] = (row: row, at: at);
    try {
      final addon = await _catalog.forget(url);
      if (addon != null && ref.mounted && _isVisited) {
        _gone[token] = _Gone(addon, row: row, at: at)
          ..isSeen = urlOf(token) == null;
      }
      _installed.removeWhere((_, own) => own == token);
      // The shelf and the runtime may have told of it before.
      if (ref.mounted) _sortDirectory();
      return null;
    } on Object catch (error) {
      return _errorOf(error);
    } finally {
      _busy.remove(token);
      _leaving.remove(token);
      _tell();
    }
  }

  /// Adds the add-on [token], which was removed in this visit, again, with its
  /// place in the history and the downloads.
  Future<StremioAdded> addAgain(String token) async {
    final gone = _gone[token];
    if (gone == null || !_busy.add(token)) return _nothing;
    _tell();
    try {
      final added = await _adding(
        () => _catalog.addAgain(gone.addon, scope: CallScope()),
      );
      // Its row goes with the first view that has it, which may be there.
      if (added.outcome is AddDone || added.outcome is AddAlready) {
        gone.isSeen = true;
        _shelfSays(_shelf);
      }
      return added;
    } finally {
      _busy.remove(token);
      _tell();
    }
  }

  /// Adds the add-on at [address], under its form's [scope]. It never throws.
  Future<StremioAdded> add(String address, {required CallScope scope}) =>
      _adding(
        () => _catalog.addRepository(
          asciiAddressOf(address.trim()),
          scope: scope,
        ),
      );

  /// Adds [entry], one of Discover's, unless its add-on is there. Its row says how
  /// far it is; a failure stands on it for the visit.
  Future<StremioAdded> install(StremioCommunityAddon entry) async {
    final token = entry.item.token;
    if (_works.runs(token)) return _nothing;
    _work(token, const HubWorkRuns(action: HubAction.install));
    final added = await _adding(
      () => _catalog.addListed(entry.transportUrl, scope: CallScope()),
    );
    if (!ref.mounted) return added;
    if (added.outcome
        case AddDone(token: final own) || AddAlready(token: final own?)) {
      _installed[token] = own;
      _added = {..._added, token: own};
    }
    _work(token, switch (added.outcome) {
      AddRefused(:final fault) => HubWorkFailed(
        action: HubAction.install,
        fault: fault,
      ),
      _ => null,
    });
    return added;
  }

  void _work(String token, HubWork? work) {
    if (!ref.mounted) return;
    _works = {
      for (final one in _works.entries)
        if (one.key != token) one.key: one.value,
      token: ?work,
    };
    _tell();
  }

  static const StremioAdded _nothing = (
    outcome: AddDropped(),
    replaced: false,
    needsSetup: false,
    onlyBrowses: false,
  );

  Future<StremioAdded> _adding(
    Future<CatalogRepositoryView> Function() act,
  ) async {
    if (_isSafeStart) return _nothing;
    AddOutcome outcome;
    try {
      final view = await act();
      return (
        outcome: AddDone(
          token: shelfTokenOf(view.url),
          name: _nameOf(view.name, view.url),
        ),
        replaced: view.replaced,
        needsSetup: view.needsSetup,
        onlyBrowses: view.onlyBrowses,
      );
    } on ExtensionCancelled {
      return _nothing;
    } on CatalogAlreadyAdded catch (error) {
      final url = error.url;
      outcome = AddAlready(
        token: url == null ? null : shelfTokenOf(url),
        name: _nameOf(error.name, url ?? ''),
      );
    } on Object catch (error) {
      outcome = AddRefused(_errorOf(error).fault);
    }
    return (
      outcome: outcome,
      replaced: false,
      needsSetup: false,
      onlyBrowses: false,
    );
  }

  static CatalogError _errorOf(Object error) => error is CatalogError
      ? error
      : CatalogUnexpected(system: _system, subject: _system.name, cause: error);

  /// What a person is told an add-on is called: its own [name], else the host of
  /// its address without what looks like a key.
  static String _nameOf(String? name, String url) {
    if (shelfText(name, max: 80) case final own?) return own;
    final host = repositoryHostOf(url);
    return host.isEmpty ? host : publicHostOf(host);
  }
}

/// An add-on that was removed in this visit: its [row], where it stood among the
/// others, and what gives it back.
class _Gone {
  _Gone(this.addon, {required this.row, required this.at});

  final ForgottenAddon addon;
  final StremioAddonRow row;
  final int at;

  /// Whether the shelf has shown the add-ons without it.
  bool isSeen = false;
}
