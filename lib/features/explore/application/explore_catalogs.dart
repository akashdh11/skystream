/// Explore's Stremio page as data (plan 3S, Task 3S-8; decisions 14, 17 and 20
/// to 22): a row for each catalog a person can browse, and the hero that rides
/// on the first of them with titles.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionCancelled,
        ExtensionFailure,
        ExtensionNeedsPerson,
        StremioCatalogPage,
        StremioMetaPreview,
        StremioRuntime;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/list_ages.dart';
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/stremio_addon_place.dart'
    show stremioAddonByRef;
import 'package:skystream/common/extensions/stremio_browse_items.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/lifecycle/pressure_drop.dart';
import 'package:skystream/common/metadata/explore_words.dart'
    show kExploreRowItems;

part 'explore_catalogs.g.dart';

/// The most rows that hold titles at once, each at most [kExploreRowItems].
const int kCatalogRowsHeld = 24;

/// The most slides the hero has.
const int kCatalogHeroSlides = 7;

/// The most genres a slide has: the hero's meta row shows up to three.
const int _slideGenres = 3;

/// The person's catalogs as Explore's Stremio page shows them: beside
/// `ExploreFeed`, and under its rules for leaving Explore, for a page over it
/// and for a critical memory warning.
///
/// **A row** asks its catalog once the page has built its slot ([slotBuilt])
/// and gives the call up when its last slot goes ([slotGone]): a weak TV runs
/// four calls at once, each for up to 20 s, so one for a row long past would
/// keep the row on screen waiting. At most [kCatalogRowsHeld] rows hold
/// titles. Past that the row longest out of view lets its own go, never one
/// with a slot nor the hero's; it asks again when it is back, mostly from what
/// the runtime keeps.
///
/// **The hero** ([wantHero]) rides on the first row that has a title with a
/// picture. An earlier row that is asked holds it back, one that is empty or
/// failed doesn't, and one nobody asked is asked for it, one at a time; of an
/// add-on that has failed it asks no other row. Once it has a row it stays
/// there, with that row's titles, until the row has none, or a refresh, the
/// page's Retry or a change of the add-ons has it look again. What it shows
/// stays meanwhile. When no row has such a title, the first that gets one later
/// brings the hero.
///
/// **By itself** a row in view is asked again once its titles are old
/// ([ListAges]): as its slot is built, and on the return to Explore, or to the
/// app over it. What shows stays until the answer lands, and a failure changes
/// nothing.
///
/// **When the add-ons change** a row that stays keeps what it shows, its call
/// and its age, wherever it moves; the others go, with their calls and a hero
/// that rides on one of them.
///
/// **While Explore isn't watched** nothing is asked: a leave ends every call,
/// and the return asks for the slots that are there then.
///
/// Every method may be called at any time, a widget's dispose too: what it
/// changes shows a microtask later, all of a turn at once.
@Riverpod(keepAlive: true)
class ExploreCatalogs extends _$ExploreCatalogs
    with PressureDrop<_Holder, ExploreCatalogsState, ExploreCatalogsState> {
  /// What the page has built, which outlives a drop: a page that was covered
  /// comes back with its slots as they were, and tells of none again.
  final _view = _View();

  @override
  ExploreCatalogsState build() {
    holdNone();
    final built = ref;
    final container = ref.container;
    final holder = _Holder(
      _view,
      stateOrNull,
      // Read at each call: one that is built again is the next call's.
      runtime: () => container.read(stremioRuntimeProvider),
      checks: ref.read(hostChecksProvider),
      watched: () => built.mounted && !built.isPaused,
      emit: (next) {
        if (built.mounted) state = next;
      },
    );
    // From the container: a listen of this element's own would pause while
    // Explore is left, and its return would show the old rows for a frame.
    final catalogs = container.listen<BrowsableCatalogs>(
      browsableCatalogsProvider,
      (_, next) => holder.listed(next),
      fireImmediately: true,
    );
    final foreground = ref.read(appLifecycleControllerProvider).foreground;
    void onForeground() {
      if (foreground.value) holder.back();
    }

    foreground.addListener(onForeground);
    ref
      ..onDispose(holder.close)
      ..onDispose(catalogs.close)
      ..onDispose(() => foreground.removeListener(onForeground));
    holdForDrop(
      holder,
      listenOnce: () => container
          .listen<ExploreCatalogsState>(exploreCatalogsProvider, (_, _) {})
          .close(),
    );
    ref.onResume(holder.back);
    // After a drop the page's slots are there already.
    holder.back();
    return holder.state;
  }

  /// A slot for the row [id] is built: one that is idle is asked, one whose
  /// titles are old is asked again.
  void slotBuilt(String id) {
    _view.built(id);
    holder?.slotBuilt(id);
  }

  /// A slot for the row [id] is gone. When it was the last, the row's call
  /// ends, but for one the hero waits for.
  void slotGone(String id) {
    _view.gone(id);
    holder?.slotGone(id);
  }

  /// The page shows the hero.
  void wantHero() {
    _view.hero = true;
    holder?.wantHero();
  }

  /// Asks the row [id], which has failed, again.
  void retryRow(String id) => holder?.retryRow(id);

  /// The page's Retry, when every row is empty or has failed: asks those
  /// again, past what the runtime keeps.
  void retry() => holder?.retry();

  /// The person pulls to refresh: what loads is cancelled, and every row in
  /// view is asked past what the runtime keeps, the empty and the failed ones
  /// too, with the hero's. Any other is asked when its slot is next built.
  ///
  /// What shows stays until its answer lands, and a failure changes nothing.
  /// It completes once these calls are over, and never fails.
  Future<void> refresh() => holder?.refresh() ?? Future<void>.value();

  /// The rows with their titles let go: one that is empty stays so, since a
  /// row that went comes back only at a refresh.
  @override
  ExploreCatalogsState get droppedState {
    final now = holder?.state ?? state;
    return ExploreCatalogsState(
      catalogs: now.catalogs,
      rows: List.unmodifiable([
        for (final row in now.rows)
          row.load is CatalogRowEmpty
              ? row
              : row._with(load: const CatalogRowIdle()),
      ]),
    );
  }
}

/// Explore's Stremio page.
@immutable
final class ExploreCatalogsState {
  const ExploreCatalogsState({
    required this.catalogs,
    this.rows = const [],
    this.hero = const CatalogHeroWaiting(),
  });

  /// The catalogs, with what the page around the rows says of the add-ons; or
  /// that they are waited for, or off.
  final BrowsableCatalogs catalogs;

  /// A row for each catalog, in their order.
  final List<CatalogRow> rows;

  final CatalogHero hero;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is ExploreCatalogsState &&
          other.catalogs == catalogs &&
          other.hero == hero &&
          listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hash(catalogs, hero, Object.hashAll(rows));

  @override
  String toString() =>
      'ExploreCatalogsState($catalogs, $hero, rows: ${rows.join(', ')})';
}

/// One catalog's row.
@immutable
final class CatalogRow {
  const CatalogRow(
    this.catalog, {
    this.load = const CatalogRowIdle(),
    this.landscape = false,
  });

  /// The catalog, with its add-on's name and icon.
  final BrowsableCatalog catalog;

  final CatalogRowLoad load;

  /// Whether its cards are landscape ones, as its first title's picture is.
  /// It stays known while the row has let its titles go.
  final bool landscape;

  /// What the row and its stops are called (`BrowsableCatalog.id`).
  String get id => catalog.id;

  CatalogRow _with({
    BrowsableCatalog? catalog,
    CatalogRowLoad? load,
    bool? landscape,
  }) => CatalogRow(
    catalog ?? this.catalog,
    load: load ?? this.load,
    landscape: landscape ?? this.landscape,
  );

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is CatalogRow &&
          other.catalog == catalog &&
          other.load == load &&
          other.landscape == landscape;

  @override
  int get hashCode => Object.hash(catalog, load, landscape);

  @override
  String toString() => '$id $load${landscape ? ', landscape' : ''}';
}

/// What a row shows.
@immutable
sealed class CatalogRowLoad {
  const CatalogRowLoad();
}

/// Not asked yet, or its titles let go: its slot asks.
final class CatalogRowIdle extends CatalogRowLoad {
  const CatalogRowIdle();

  @override
  String toString() => 'idle';
}

/// Asked, with nothing to show yet.
final class CatalogRowLoading extends CatalogRowLoad {
  const CatalogRowLoading();

  @override
  String toString() => 'loading';
}

/// Its titles: the first [kExploreRowItems], each once.
final class CatalogRowShown extends CatalogRowLoad {
  const CatalogRowShown(this.items);

  final List<BrowseItem> items;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is CatalogRowShown && listEquals(other.items, items);

  @override
  int get hashCode => Object.hashAll(items);

  @override
  String toString() => 'shown ${items.length}';
}

/// Its catalog has no title: the row goes (decision 17).
final class CatalogRowEmpty extends CatalogRowLoad {
  const CatalogRowEmpty();

  @override
  String toString() => 'empty';
}

/// Its catalog couldn't be had: the row stays, with Retry.
final class CatalogRowFailed extends CatalogRowLoad {
  const CatalogRowFailed(this.reason, {this.host});

  final FailureReason reason;

  /// What `HostChecks.verify` takes when [reason] is
  /// [FailureReason.needsCheck], while the check wants a person or is under
  /// way: once it clears, the row asks again by itself. With none, Retry is
  /// all there is.
  final String? host;

  @override
  bool operator ==(Object other) =>
      other is CatalogRowFailed && other.reason == reason && other.host == host;

  @override
  int get hashCode => Object.hash(reason, host);

  @override
  String toString() => 'failed (${reason.name})';
}

/// What the hero shows.
@immutable
sealed class CatalogHero {
  const CatalogHero();
}

/// No row can tell yet.
final class CatalogHeroWaiting extends CatalogHero {
  const CatalogHeroWaiting();

  @override
  String toString() => 'hero waiting';
}

/// Titles of [catalog]'s row, at most [kCatalogHeroSlides], those with a
/// background first. Where no title of the page has a picture, a row's first
/// titles without one, as on Home (`homeHeroOf`).
final class CatalogHeroShown extends CatalogHero {
  const CatalogHeroShown(this.catalog, this.slides, {required this.genres});

  /// The catalog it rides on, with its add-on's name.
  final BrowsableCatalog catalog;

  /// Each with a background or a poster, or none with either.
  final List<BrowseItem> slides;

  /// The first genres of each of [slides], [_slideGenres] at most.
  final List<List<String>> genres;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is CatalogHeroShown &&
          other.catalog == catalog &&
          listEquals(other.slides, slides) &&
          other.genres.length == genres.length &&
          genres.indexed.every((of) => listEquals(of.$2, other.genres[of.$1]));

  @override
  int get hashCode => Object.hash(catalog, Object.hashAll(slides));

  /// Whether no slide has a picture. It is a hero for want of a better one: a
  /// row that gets a title with a picture takes its place.
  bool get _isBare => slides.every((slide) => !_hasPicture(slide));

  @override
  String toString() => 'hero of ${catalog.id}, ${slides.length} slides';
}

/// No row shows a title; one that gets some later brings the hero.
final class CatalogHeroNone extends CatalogHero {
  const CatalogHeroNone();

  @override
  String toString() => 'no hero';
}

bool _hasPicture(BrowseItem item) =>
    item.backdropUrl != null || item.posterUrl != null;

/// What the page has built, and how old its rows are.
final class _View {
  /// How many slots each row has: two for a moment as one moves.
  final _slots = <String, int>{};

  /// The rows built or asked, the one longest out of view first.
  final recent = <String>{};

  final ages = ListAges<String>();

  /// Whether the page has shown the hero.
  bool hero = false;

  bool has(String id) => _slots.containsKey(id);

  void built(String id) {
    _slots.update(id, (slots) => slots + 1, ifAbsent: () => 1);
    touch(id);
  }

  void gone(String id) {
    final slots = _slots[id];
    if (slots == null) return;
    if (slots > 1) {
      _slots[id] = slots - 1;
    } else {
      _slots.remove(id);
    }
    touch(id);
  }

  void touch(String id) => recent
    ..remove(id)
    ..add(id);
}

/// What one build of [ExploreCatalogs] holds: the rows and the hero as they
/// are, and the calls that run, at most one for each row. It reads no `ref`,
/// and gives nothing once closed: its build disposed, or dropped.
final class _Holder extends PressureDropHolder {
  _Holder(
    this._view,
    ExploreCatalogsState? before, {
    required StremioRuntime Function() runtime,
    required HostChecks checks,
    required bool Function() watched,
    required void Function(ExploreCatalogsState next) emit,
  }) : _readRuntime = runtime,
       _checks = checks,
       _isWatched = watched,
       _emit = emit,
       _catalogs = before?.catalogs ?? const BrowsableCatalogsWaiting() {
    _setRows([...?before?.rows]);
  }

  final _View _view;
  final StremioRuntime Function() _readRuntime;
  final HostChecks _checks;
  final bool Function() _isWatched;
  final void Function(ExploreCatalogsState next) _emit;

  BrowsableCatalogs _catalogs;
  List<CatalogRow> _rows = const [];

  /// Where each row stands in [_rows], by its id.
  Map<String, int> _places = const {};

  /// The genres of each title of a row that shows some, by the row's id: the
  /// hero's alone to say, so no row holds them.
  final _genres = <String, List<List<String>>>{};

  CatalogHero _hero = const CatalogHeroWaiting();

  /// Whether the hero looks for its row: it asks the rows nobody asked, and
  /// waits for those that load. Else it stays on the one it has, or, when it
  /// found none, takes the first that gets a title for it, and asks nothing.
  bool _heroLooks = true;

  /// The rows this look has found nothing in. It asks none of them again: one
  /// that has let its titles go since reads as idle.
  final _passed = <String>{};

  /// The row whose call the hero waits for.
  String? _heroAwaits;

  /// The calls that run, each by its row and as its scope.
  final _calls = <String, CallScope>{};
  final _scope = CallScope();

  /// The rows that wait for a site's check to clear, each with when it was
  /// asked; and the listen to the checks while there are any.
  final _checked = <String, DateTime>{};
  StreamSubscription<void>? _checkWatch;

  /// Whether a return is yet to ask, a microtask on ([back]): a build ends
  /// with one.
  bool _returning = true;
  int _returns = 0;

  bool _emitDue = false;
  bool _closed = false;

  @override
  bool get closed => _closed;

  @override
  bool get watched => !_closed && _isWatched();

  /// Whether a call may be made: Explore shows, and its return has asked.
  /// `ExploreFeed` tells why the return waits a microtask.
  bool get _asking => watched && !_returning;

  ExploreCatalogsState get state => ExploreCatalogsState(
    catalogs: _catalogs,
    rows: List.unmodifiable(_rows),
    hero: _hero,
  );

  // -- Its life ----------------------------------------------------------------

  /// Explore is left, or covered: every call ends.
  @override
  void leave() {
    if (_closed) return;
    _heroAwaits = null;
    [..._calls.keys].forEach(_giveUp);
  }

  /// Explore, or the app over it, is back: a microtask on, while Explore
  /// shows, the rows with a slot ask what they need.
  void back() {
    if (_closed) return;
    final at = ++_returns;
    _returning = true;
    scheduleMicrotask(() {
      if (at != _returns) return;
      _returning = false;
      _askBuilt();
      _lookForHero();
    });
  }

  @override
  void drop() => close();

  void close() {
    if (_closed) return;
    _closed = true;
    _calls.clear();
    _scope.cancel();
    _unwatchChecks();
  }

  /// Gives the state, a microtask on: never inside a frame's build, a
  /// widget's dispose or a lifecycle callback, where none may be set.
  void _changed() {
    if (_emitDue || _closed) return;
    _emitDue = true;
    scheduleMicrotask(() {
      _emitDue = false;
      if (!_closed) _emit(state);
    });
  }

  // -- The rows ----------------------------------------------------------------

  CatalogRow? _rowOf(String id) {
    final at = _places[id];
    return at == null ? null : _rows[at];
  }

  void _setRows(List<CatalogRow> rows) {
    _rows = rows;
    _places = {for (final (at, row) in rows.indexed) row.id: at};
  }

  void _put(CatalogRow row) {
    _rows[_places[row.id]!] = row;
    _changed();
  }

  /// The catalogs are [next].
  void listed(BrowsableCatalogs next) {
    if (_closed) return;
    // Its runtime is built again, and gets its add-ons back in a moment.
    if (next is BrowsableCatalogsWaiting && _rows.isNotEmpty) return;
    _catalogs = next;
    final before = {for (final row in _rows) row.id: row};
    _setRows([
      if (next is BrowsableCatalogsListed)
        for (final catalog in next.catalogs)
          before.remove(catalog.id)?._with(catalog: catalog) ??
              CatalogRow(catalog),
    ]);
    for (final id in before.keys) {
      _giveUp(id);
      _checked.remove(id);
      _genres.remove(id);
      _view
        ..ages.forget(id)
        ..recent.remove(id);
    }
    _changed();
    _askBuilt();
    _lookAnew();
  }

  void slotBuilt(String id) {
    if (_asking) _askIfNeeded(id);
  }

  void slotGone(String id) {
    if (_view.has(id) || id == _heroAwaits || !_calls.containsKey(id)) return;
    _giveUp(id);
    // It may have held the hero back.
    _lookForHero();
  }

  /// Asks each row that has a slot and needs it, from the top.
  void _askBuilt() {
    if (!_asking) return;
    for (final row in _rows) {
      if (_view.has(row.id)) _askIfNeeded(row.id);
    }
  }

  /// Asks the row [id] when it is idle, or its answer is old.
  void _askIfNeeded(String id) {
    switch (_rowOf(id)?.load) {
      case CatalogRowIdle():
      case CatalogRowShown() || CatalogRowEmpty() when _view.ages.isDue(id):
        unawaited(_ask(id));
      case _:
        break;
    }
  }

  /// Asks the row [id] for its catalog's first page, unless a call of it runs,
  /// and completes once that has landed or was given up. A row with nothing to
  /// show reads as loading meanwhile; any other stays as it is.
  Future<void> _ask(String id) async {
    if (_calls.containsKey(id)) return;
    final row = _rowOf(id)!;
    final runtime = _runtime();
    final addon = runtime == null
        ? null
        : stremioAddonByRef(runtime.enabledAddons, row.catalog.addonRef);
    // Its add-on has just gone: the list is about to say so.
    if (runtime == null || addon == null) return;
    final askedAt = clock.now();
    final scope = _calls[id] = CallScope(parent: _scope);
    _view.touch(id);
    if (row.load is CatalogRowIdle) {
      _put(row._with(load: const CatalogRowLoading()));
    }
    StremioCatalogPage? page;
    Object? failure;
    try {
      page = await runtime.catalogPage(
        addon,
        row.catalog.catalog,
        scope: scope,
      );
    } on Object catch (error) {
      failure = error;
    }
    // Given up meanwhile, or closed.
    if (!identical(_calls[id], scope)) return;
    _calls.remove(id);
    scope.detach();
    if (failure is ExtensionCancelled) {
      // Its runtime has closed. One built in its place may have the add-on
      // back already, and then the list tells of no change.
      _backToIdle(id);
      if (identical(_runtime(), runtime)) return;
      _askBuilt();
    } else if (page != null) {
      _landTitles(id, _titlesOf(page), row.catalog.addonRef);
    } else {
      _landFailure(id, failure!, askedAt);
    }
    _lookForHero();
    _letGo();
  }

  StremioRuntime? _runtime() {
    try {
      return _readRuntime();
    } on Object {
      return null;
    }
  }

  void _landTitles(
    String id,
    List<StremioMetaPreview> titles,
    String addonRef,
  ) {
    _view.ages.answered(id);
    _noCheck(id);
    final row = _rowOf(id)!;
    if (titles.isEmpty) {
      _genres.remove(id);
      _put(row._with(load: const CatalogRowEmpty()));
      return;
    }
    _genres[id] = [
      for (final title in titles)
        List.unmodifiable(title.genres.take(_slideGenres)),
    ];
    final items = List<BrowseItem>.unmodifiable([
      for (final title in titles)
        stremioBrowseItemOf(title, addonRef: addonRef),
    ]);
    _put(
      row._with(load: CatalogRowShown(items), landscape: items.first.landscape),
    );
  }

  /// A row that has had its answer keeps it.
  void _landFailure(String id, Object failure, DateTime askedAt) {
    final row = _rowOf(id)!;
    if (row.load is CatalogRowShown || row.load is CatalogRowEmpty) return;
    final host = failure is ExtensionNeedsPerson
        ? _hostWanted(failure, askedAt)
        : null;
    _put(
      row._with(
        load: CatalogRowFailed(
          failure is ExtensionFailure
              ? failureReasonOf(failure)
              : FailureReason.other,
          host: host,
        ),
      ),
    );
    if (host == null) {
      _noCheck(id);
    } else {
      _checked[id] = askedAt;
      _checkWatch ??= _checks.changes.listen((_) => _onChecks());
    }
  }

  /// The host to verify after [failure], by Home's rule: that of the newest
  /// check its add-on has met since [askedAt], while the check wants a person
  /// or is under way. The failure's own host is no use: a check is filed, and
  /// passed, by site (`example.com` for `addon.example.com`). Nor is a check
  /// that has cleared: a row that asked again for it might never stop.
  String? _hostWanted(ExtensionNeedsPerson failure, DateTime askedAt) {
    final check = _checks.latestFor(
      checkSourceOfProvider(failure.extension, null),
      since: askedAt,
    );
    return check != null && (check.wantsPerson || check.pending)
        ? check.host
        : null;
  }

  /// Ends the row [id]'s call, when one runs. A row that showed old titles
  /// still does, and they are still old.
  void _giveUp(String id) {
    final scope = _calls.remove(id);
    if (scope == null) return;
    scope.cancel();
    _backToIdle(id);
  }

  void _backToIdle(String id) {
    final row = _rowOf(id);
    if (row != null && row.load is CatalogRowLoading) _reset(row);
  }

  /// [row] shows nothing again: its slot asks, now or when it is next built,
  /// unless a call of it runs already.
  void _reset(CatalogRow row) {
    _noCheck(row.id);
    _genres.remove(row.id);
    _put(
      row._with(
        load: _calls.containsKey(row.id)
            ? const CatalogRowLoading()
            : const CatalogRowIdle(),
      ),
    );
  }

  /// Lets the titles of the rows longest out of view go, while more than
  /// [kCatalogRowsHeld] rows hold some.
  void _letGo() {
    var held = _rows.where((row) => row.load is CatalogRowShown).length;
    final hero = _hero;
    for (final id in [..._view.recent]) {
      if (held <= kCatalogRowsHeld) return;
      final row = _rowOf(id);
      if (row == null) {
        _view.recent.remove(id);
      } else if (row.load is CatalogRowShown &&
          !_view.has(id) &&
          !_calls.containsKey(id) &&
          !(hero is CatalogHeroShown && hero.catalog.id == id)) {
        _view.ages.forget(id);
        _reset(row);
        held--;
      }
    }
  }

  /// [page]'s first [kExploreRowItems] titles, each once.
  static List<StremioMetaPreview> _titlesOf(StremioCatalogPage page) {
    final seen = <(String, String)>{};
    return [
      ...page.items
          .where((title) => seen.add((title.type, title.id)))
          .take(kExploreRowItems),
    ];
  }

  // -- The hero ----------------------------------------------------------------

  void wantHero() => _lookForHero();

  /// Starts the hero's look from the top.
  void _startLook() {
    _heroLooks = true;
    _passed.clear();
  }

  /// Starts it on a page whose rows are others, or have nothing to show: one
  /// that had no hero, or whose hero went with its row, waits for one.
  void _lookAnew() {
    final hero = _hero;
    if (hero is! CatalogHeroShown || _rowOf(hero.catalog.id) == null) {
      _hero = const CatalogHeroWaiting();
    }
    _startLook();
    _lookForHero();
  }

  /// Has the hero follow its row, or look on for one. A row it no longer
  /// waits for, with no slot, gives its call up.
  void _lookForHero() {
    if (_closed || !_view.hero) return;
    final awaited = _heroAwaits;
    _heroAwaits = null;
    final next = _nextHero();
    if (next != null) {
      _heroLooks = false;
      _hero = next;
      _changed();
    }
    if (awaited != null && awaited != _heroAwaits && !_view.has(awaited)) {
      _giveUp(awaited);
    }
  }

  /// The hero as the rows have it now, or null while it is yet to be told.
  CatalogHero? _nextHero() {
    if (_hero case final CatalogHeroShown hero
        when !_heroLooks && !hero._isBare) {
      final riding = _heroOf(_rowOf(hero.catalog.id));
      if (riding != null) return riding;
      _startLook();
    }
    if (_catalogs is BrowsableCatalogsWaiting && _rows.isEmpty) return null;
    final failed = <String>{};
    for (final row in _rows) {
      final CatalogRow(:id, :catalog, :load) = row;
      if (_heroLooks &&
          load is CatalogRowIdle &&
          !_passed.contains(id) &&
          !failed.contains(catalog.addonRef)) {
        if (!_asking) return null;
        unawaited(_ask(id));
        // None is made when its add-on has just gone: the list tells soon.
        if (!_calls.containsKey(id)) return null;
      }
      if (_calls.containsKey(id)) {
        if (_heroLooks) _heroAwaits = id;
        return null;
      }
      if (_heroOf(row) case final hero?) return hero;
      if (load is CatalogRowFailed) failed.add(catalog.addonRef);
      if (load is! CatalogRowIdle) _passed.add(id);
    }
    return _bareHero() ?? const CatalogHeroNone();
  }

  /// The hero of a page where no title has a picture, or null when none shows:
  /// on the row it is on already, else on the first that shows titles.
  CatalogHero? _bareHero() {
    final on = switch (_hero) {
      CatalogHeroShown(:final catalog) => _rowOf(catalog.id),
      _ => null,
    };
    for (final row in [?on, ..._rows]) {
      if (_heroOf(row, bare: true) case final hero?) return hero;
    }
    return null;
  }

  /// The hero that rides on [row], or null when it has no title with a
  /// picture; its first titles as they are when [bare].
  CatalogHero? _heroOf(CatalogRow? row, {bool bare = false}) {
    if (row == null) return null;
    if (row.load case CatalogRowShown(:final items)) {
      final slides = [
        ...items.indexed.where((title) => title.$2.backdropUrl != null),
        ...items.indexed.where(
          (title) => title.$2.backdropUrl == null && title.$2.posterUrl != null,
        ),
        if (bare) ...items.indexed.where((title) => !_hasPicture(title.$2)),
      ].take(kCatalogHeroSlides);
      if (slides.isEmpty) return null;
      final genres = _genres[row.id];
      return CatalogHeroShown(
        row.catalog,
        List.unmodifiable([for (final (_, item) in slides) item]),
        genres: List.unmodifiable([
          for (final (at, _) in slides) genres?[at] ?? const <String>[],
        ]),
      );
    }
    return null;
  }

  // -- Asking again ------------------------------------------------------------

  void retryRow(String id) {
    final row = _rowOf(id);
    if (!_asking || row?.load is! CatalogRowFailed) return;
    _reset(row!);
    unawaited(_ask(id));
  }

  void retry() {
    if (!_asking) return;
    final again = [
      for (final row in _rows)
        if (row.load is CatalogRowEmpty || row.load is CatalogRowFailed) row,
    ];
    _forgetKept({for (final row in again) row.catalog.addonRef});
    again.forEach(_reset);
    _askBuilt();
    _lookAnew();
  }

  Future<void> refresh() async {
    if (!_asking) return;
    [..._calls.keys].forEach(_giveUp);
    // The runtime ends a cancelled request a microtask on: a call made before
    // that would join it.
    await null;
    if (!_asking) return;
    _forgetKept({for (final row in _rows) row.catalog.addonRef});
    _view.ages.refreshed();
    final hero = _hero;
    final calls = <Future<void>>[];
    for (final row in [..._rows]) {
      if (_view.has(row.id) ||
          hero is CatalogHeroShown && hero.catalog.id == row.id) {
        calls.add(_ask(row.id));
      } else if (row.load is CatalogRowFailed) {
        _reset(row);
      }
    }
    _startLook();
    _lookForHero();
    await Future.wait(calls);
  }

  /// Has the runtime ask the add-ons of [refs] anew: it keeps an answer for a
  /// while, an empty one too.
  void _forgetKept(Set<String> refs) {
    final runtime = _runtime();
    if (runtime == null) return;
    for (final ref in refs) {
      final addon = stremioAddonByRef(runtime.enabledAddons, ref);
      if (addon != null) runtime.invalidate(addon);
    }
  }

  /// Makes each row whose site's check has cleared idle again, so that it asks
  /// now, or on the return.
  void _onChecks() {
    var cleared = false;
    for (final MapEntry(key: id, value: askedAt) in _checked.entries.toList()) {
      final row = _rowOf(id);
      if (row?.load case CatalogRowFailed(:final host?)
          when _hasCleared(host, askedAt)) {
        cleared = true;
        _reset(row!);
      }
    }
    if (cleared) _askBuilt();
  }

  /// Whether [host]'s check, met since [askedAt], is cleared.
  bool _hasCleared(String host, DateTime askedAt) => _checks
      .since(askedAt)
      .any(
        (check) => check.host == host && check.state == HostCheckState.cleared,
      );

  /// The row [id] waits for no check.
  void _noCheck(String id) {
    if (_checked.remove(id) != null && _checked.isEmpty) _unwatchChecks();
  }

  void _unwatchChecks() {
    final watch = _checkWatch;
    _checkWatch = null;
    if (watch != null) unawaited(watch.cancel());
  }
}
