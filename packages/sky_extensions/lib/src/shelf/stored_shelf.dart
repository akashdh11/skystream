/// The shelf of a system whose lists lie in the stores (plans 6C-4, 6D-5 and
/// 6G-3b).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureKinds,
        ExtensionFailureRecord,
        ExtensionFailureStore,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore;

import '../catalog/catalog_fault.dart' show catalogFaultOf;
import '../catalog/catalog_versions.dart' show addressKeyOf;
import '../catalog/load_fault.dart' show loadFaultOf;
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'shelf_text.dart';

/// What one system's lists and rows are to a [StoredShelf]. What reads a list or
/// details does so on a worker, and never throws for what is written in them.
abstract interface class ShelfFormat {
  ExtensionSystem get system;

  /// Whether an extension is there once it was installed, and its row says so.
  ///
  /// Of a system without installs, everything that is listed is there. What is
  /// on counts as installed: what the person switched on, or whoever wrote the
  /// list and the person not off, as far as this device runs it. Its row is
  /// that choice and nothing else, and what the person has seen is noted beside
  /// its repository ([ExtensionRepositoryStore.seenPackages]).
  bool get hasInstalls;

  /// [listing], the stored list of the repository at [url]; null when it won't
  /// read.
  Future<ShelfList?> readList(String listing, {required String url});

  /// What the installs of [details] left of their extensions, by the id's text.
  /// One whose details can't be read is missing in the answer.
  Future<Map<String, ShelfItem>> readDetails(
    List<(ExtensionId id, String details)> details,
  );

  /// Whether [listed] is a later version than [installed].
  bool isNewer(String? listed, String installed);

  /// The name an extension has of its own in [id], for one that gives no other
  /// and for the search.
  String ownNameOf(ExtensionId id);

  /// A label for [address], `<system>:<host>`, or the system alone when no host
  /// reads: never what could hold a key.
  String labelOf(String address);
}

/// A system's hub, read from the stores.
///
/// **What it keeps.** Of each active repository the rows its stored list
/// made, by its address and `lastUpdatedAt`, which a check moves exactly when
/// it stores another list. So an install, a switch, a seen mark and a failure
/// decode nothing, and a list that changed is decoded alone. A list without
/// that date, as the import from v2 may have written one, goes by
/// `lastCheckedAt`: each check moves it, so it is decoded once for each.
///
/// **One at a time.** The lists are read one after another, on a worker each,
/// whoever asks: neither two texts nor two decoded lists are ever held.
///
/// **In turns.** What is left to do on the calling isolate grows with what is
/// installed and listed, so it is done in turns with whatever else waits there
/// ([_Reading.isDue]).
///
/// **Without installs** ([ShelfFormat.hasInstalls]) only the lists say what is
/// on. So nothing is told before they are read: a first step without a row would
/// make each of them one that was just installed.
base class StoredShelf implements ExtensionShelf {
  /// A shelf over the stores its getters give, each read where it is used.
  StoredShelf(
    this._format, {
    required this._repositories,
    required this._plugins,
    required this._failures,
  });

  /// Whether the list of a repository that is switched off is read too. It isn't
  /// where that switch takes all that the repository lists off the page.
  @protected
  bool get readsSwitchedOff => false;

  final ShelfFormat _format;
  final ExtensionRepositoryStore Function() _repositories;
  final ExtensionPluginStore Function() _plugins;
  final ExtensionFailureStore Function() _failures;

  /// What was made of the lists of the active repositories, by address.
  final Map<String, _Kept> _kept = {};

  /// Which of those lists has an extension.
  _Listings _listings = _Listings(const []);

  /// What an address says without its list, by address: of the repositories,
  /// and of where the installed extensions came from.
  final Map<String, _Address> _addresses = {};

  /// The plugins' rows of the last view, and the same by id.
  ({
    List<ExtensionPluginRecord> rows,
    Map<ExtensionId, ExtensionPluginRecord> byId,
  })
  _known = (rows: const [], byId: const {});

  /// What was made of the installed plugins' rows, and of their details, the
  /// latter good for the version they were read at.
  final Map<ExtensionId, _Told> _told = {};
  final Map<ExtensionId, ({String version, ShelfItem? item})> _ofDetails = {};

  /// What was noted as seen, of a system without installs, by repository, and
  /// the lengths of the notes it was read from.
  ({List<(String url, int length)> at, Map<String, Set<String>> seen}) _notes =
      (at: const [], seen: const {});

  /// The end of the last reading of a list that was asked for.
  Future<void> _turn = Future.value();

  /// How many lists were handed to a worker, for tests.
  @visibleForTesting
  int debugListsRead = 0;

  /// How many times details were handed to a worker, for tests.
  @visibleForTesting
  int debugDetailsRead = 0;

  @override
  Stream<ShelfView> read({
    ShelfView? last,
    ShelfRows Function()? rows,
    Future<bool> Function()? goesOn,
  }) {
    final reading = _Reading(
      last,
      rows == null ? _stored : () async => rows(),
      goesOn,
    );
    late final StreamController<ShelfView> steps;
    steps = StreamController(
      onListen: () async {
        try {
          await _read(reading, steps.add);
        } on Object catch (error, stack) {
          if (!reading.stopped) steps.addError(error, stack);
        }
        await steps.close();
      },
      onCancel: () => reading.stopped = true,
    );
    return steps.stream;
  }

  Future<ShelfRows> _stored() async => (
    plugins: await _plugins().list(_format.system),
    failures: await _failures().list(system: _format.system),
  );

  Future<void> _read(_Reading reading, void Function(ShelfView) tell) async {
    var repositories = await _active();
    if (reading.stopped) return;
    var unread = _unread(repositories);
    var told = false;
    if (unread != null &&
        (_format.hasInstalls || reading.last?.repositories != null)) {
      final view = await _viewOf(repositories, reading);
      if (view == null) return;
      tell(view);
      told = true;
    }
    while (unread != null) {
      if (reading.goesOn case final goesOn?) {
        if (!await goesOn() || reading.stopped) return;
      }
      await _readList(unread, reading);
      if (reading.stopped) return;
      repositories = await _active();
      if (reading.stopped) return;
      _dropGone(repositories, reading);
      unread = _unread(repositories);
    }
    _dropGone(repositories, reading);
    final untold = await _untold(repositories, reading);
    if (untold == null) return;
    if (untold.isNotEmpty) {
      if (!told) {
        final view = await _viewOf(repositories, reading);
        if (view == null) return;
        tell(view);
      }
      await _readDetails(untold);
      if (reading.stopped) return;
    }
    final view = await _viewOf(repositories, reading, whole: true);
    if (view != null) tell(view);
  }

  Future<List<ExtensionRepository>> _active() async => [
    for (final row in await _repositories().list(_format.system))
      if (row.state == ExtensionRepository.activeState) row,
  ];

  /// The first of [rows] whose list has to be read, or null.
  ExtensionRepository? _unread(List<ExtensionRepository> rows) =>
      rows.where((row) => _isRead(row) && !_isFresh(row)).firstOrNull;

  bool _isRead(ExtensionRepository row) => row.enabled || readsSwitchedOff;

  bool _isFresh(ExtensionRepository row) {
    final kept = _kept[row.url];
    return kept != null && kept.at == _dateOf(row);
  }

  /// The date that moves whenever [row] has another list.
  static DateTime? _dateOf(ExtensionRepository row) =>
      row.lastUpdatedAt ?? row.lastCheckedAt;

  /// Reads the list of [row], in its turn: whoever asked before is done, and
  /// may have read it.
  Future<void> _readList(ExtensionRepository row, _Reading reading) async {
    final before = _turn;
    final done = Completer<void>();
    _turn = done.future;
    try {
      await before;
      if (reading.stopped || _isFresh(row)) return;
      final stored = await _repositories().withListing(_format.system, row.url);
      if (reading.stopped || stored == null) return;
      final listing = stored.listingJson;
      ShelfList? list;
      if (listing != null) {
        debugListsRead++;
        list = await _away(() => _format.readList(listing, url: row.url));
      }
      if (reading.stopped) return;
      _kept[row.url] = _Kept(row.url, _dateOf(stored.row), list);
      reading.read.add(row.url);
    } finally {
      done.complete();
    }
  }

  /// Lets go of what isn't active any more, and of an answer that came for a
  /// repository switched off meanwhile.
  void _dropGone(List<ExtensionRepository> rows, _Reading reading) {
    final active = {for (final row in rows) row.url: row};
    _kept.removeWhere((url, _) {
      final row = active[url];
      return row == null || (!_isRead(row) && reading.read.contains(url));
    });
  }

  /// The view of [rows] as they are, with what is kept of their lists; null
  /// when [reading] was stopped. A [whole] one is made when every list has been
  /// read.
  Future<ShelfView?> _viewOf(
    List<ExtensionRepository> rows,
    _Reading reading, {
    bool whole = false,
  }) async {
    final (:plugins, :failures) = await reading.rows();
    if (reading.stopped) return null;
    final byId = await _byId(plugins, reading);
    if (byId == null) return null;
    if (!_format.hasInstalls) reading.seen = await _seenNow();
    if (reading.stopped) return null;
    final last = reading.last;
    final shown = whole || last?.repositories != null;
    final repositories = shown
        ? await _repositoriesOf(
            rows,
            plugins,
            byId,
            reading,
            last: whole ? null : last,
          )
        : null;
    if (reading.stopped) return null;

    // Newest first, so the first of an extension is the one that counts.
    final newest = <ExtensionId, ExtensionFailureRecord>{};
    for (final failure in failures) {
      if (reading.isDue() && !await reading.rest()) return null;
      newest.putIfAbsent(failure.id, () => failure);
    }
    if (!_format.hasInstalls) {
      final on = await _switchedOn(
        repositories ?? const [],
        byId,
        newest,
        reading,
      );
      if (on == null) return null;
      if (whole) _forget(rows, on, byId);
      return ShelfView(
        installed: List.unmodifiable(on),
        repositories: repositories,
      );
    }
    final listings = _listingsOf(rows);
    // That nobody lists one is known once nothing is left that could. While
    // the lists are being read what was said before holds; a list that was
    // never read, or is too long to be shown whole, could have it unseen.
    final couldHide = listings.lists.any((one) => one.list.cut);
    final all = whole && repositories!.every((one) => one.isRead);
    final installed = <ShelfInstalled>[];
    for (final row in plugins) {
      if (!row.installed) continue;
      final failure = newest[row.id];
      final steps = _stepsOf(row, listings) + _stepsOfFault(failure);
      if (reading.isDue(steps) && !await reading.rest()) return null;
      installed.add(
        _installedOf(
          row,
          listings.of(row.id.id),
          failure,
          unlisted:
              !couldHide &&
              (whole ? all : reading.saidUnlisted.contains(row.id)),
        ),
      );
    }
    if (whole) _forget(rows, installed, byId);
    return ShelfView(
      installed: List.unmodifiable(installed),
      repositories: repositories,
    );
  }

  /// What is on of what [repositories] list, by name, for a system without
  /// installs; null when [reading] was stopped.
  Future<List<ShelfInstalled>?> _switchedOn(
    List<ShelfRepository> repositories,
    Map<ExtensionId, ExtensionPluginRecord> byId,
    Map<ExtensionId, ExtensionFailureRecord> newest,
    _Reading reading,
  ) async {
    var parts = <List<ShelfInstalled>>[];
    for (final repository in repositories) {
      if (!repository.enabled) continue;
      final part = <ShelfInstalled>[];
      for (final item in repository.items ?? const <ShelfItem>[]) {
        final failure = newest[item.id];
        final steps = 2 + _stepsOfFault(failure);
        if (reading.isDue(steps) && !await reading.rest()) return null;
        final isOn =
            byId[item.id]?.enabled ??
            !item.marks.contains(ShelfMark.offByDefault);
        if (!isOn || item.marks.contains(ShelfMark.notHere)) continue;
        part.add(
          ShelfInstalled(
            item: item,
            version: item.version ?? '',
            enabled: true,
            repository: repository.token,
            fromOwn: true,
            failure: failure == null ? null : _failureOf(failure),
          ),
        );
      }
      if (part.isNotEmpty) parts.add(part);
    }
    // Each list is in order already, so they are joined two by two.
    while (parts.length > 1) {
      final joined = <List<ShelfInstalled>>[];
      for (var i = 0; i < parts.length; i += 2) {
        final other = i + 1 < parts.length ? parts[i + 1] : null;
        final both = other == null
            ? parts[i]
            : await _joined(parts[i], other, reading);
        if (both == null) return null;
        joined.add(both);
      }
      parts = joined;
    }
    return parts.firstOrNull ?? const [];
  }

  /// [a] and [b], each in the order of [ShelfList.compare], as one; null when
  /// [reading] was stopped.
  static Future<List<ShelfInstalled>?> _joined(
    List<ShelfInstalled> a,
    List<ShelfInstalled> b,
    _Reading reading,
  ) async {
    final joined = <ShelfInstalled>[];
    var i = 0;
    var j = 0;
    while (i < a.length && j < b.length) {
      if (reading.isDue() && !await reading.rest()) return null;
      joined.add(
        ShelfList.compare(a[i].item, b[j].item) <= 0 ? a[i++] : b[j++],
      );
    }
    return joined
      ..addAll(a.skip(i))
      ..addAll(b.skip(j));
  }

  /// What is noted as seen now, decoded only when more was noted.
  Future<Map<String, Set<String>>> _seenNow() async {
    final store = _repositories();
    final at = await store.seenLengths(_format.system);
    if (!listEquals(_notes.at, at)) {
      // Asked for after the lengths: what is noted in between is read again.
      _notes = (at: at, seen: await store.seenPackages(_format.system));
    }
    return _notes.seen;
  }

  /// [plugins] by id, made once for as long as they are the same rows; null
  /// when [reading] was stopped.
  Future<Map<ExtensionId, ExtensionPluginRecord>?> _byId(
    List<ExtensionPluginRecord> plugins,
    _Reading reading,
  ) async {
    if (identical(_known.rows, plugins)) return _known.byId;
    final byId = <ExtensionId, ExtensionPluginRecord>{};
    for (final row in plugins) {
      if (reading.isDue() && !await reading.rest()) return null;
      byId[row.id] = row;
    }
    _known = (rows: plugins, byId: byId);
    return byId;
  }

  /// [rows] with what is kept of their lists, and of one that has nothing kept
  /// what [last] shows. Of no use when [reading] was stopped.
  Future<List<ShelfRepository>> _repositoriesOf(
    List<ExtensionRepository> rows,
    List<ExtensionPluginRecord> plugins,
    Map<ExtensionId, ExtensionPluginRecord> byId,
    _Reading reading, {
    required ShelfView? last,
  }) async {
    final before = {
      for (final one in last?.repositories ?? const <ShelfRepository>[])
        one.token: one,
    };
    final repositories = <ShelfRepository>[];
    for (final row in rows) {
      final kept = _kept[row.url];
      final address = _addressOf(row.url);
      final old = kept == null ? before[address.token] : null;
      final items = kept == null
          ? old?.items
          // The import from v2 leaves a list without its date, and nobody has
          // said yet what in it a person knows: the first check does.
          : row.lastUpdatedAt == null
          ? kept.list?.items
          : await _marked(kept, plugins, byId, reading);
      if (reading.stopped) break;
      final error = row.lastError;
      repositories.add(
        ShelfRepository(
          token: address.token,
          url: row.url,
          kind: row.kind,
          name: _nameOf(row, kept) ?? old?.name,
          description: kept?.list?.description ?? old?.description,
          host: address.host,
          position: row.position,
          enabled: row.enabled,
          checkedAt: row.lastCheckedAt,
          fault: error == null ? null : catalogFaultOf(error),
          from: _collectionOf(address.key, rows),
          items: items,
          follows: kept?.list?.follows?.length ?? old?.follows,
          // [last] is there for a view that another one follows.
          isComing:
              last != null &&
              kept == null &&
              !(old?.isRead ?? false) &&
              row.lastUpdatedAt != null &&
              _isRead(row),
        ),
      );
    }
    return List.unmodifiable(repositories);
  }

  /// The name of the first collection among [rows] that lists the repository
  /// of [key], or its host when it has none.
  String? _collectionOf(String key, List<ExtensionRepository> rows) {
    for (final row in rows) {
      final kept = _kept[row.url];
      if (!(kept?.list?.follows?.contains(key) ?? false)) continue;
      final name = _nameOf(row, kept) ?? _addressOf(row.url).host;
      if (name != null) return name;
    }
    return null;
  }

  /// [kept]'s items, those marked new that a person hasn't seen, as [plugins]
  /// say, or [_Reading.seen]; the very list of before when no mark moved. Null
  /// for a collection, and when [reading] was stopped.
  Future<List<ShelfItem>?> _marked(
    _Kept kept,
    List<ExtensionPluginRecord> plugins,
    Map<ExtensionId, ExtensionPluginRecord> byId,
    _Reading reading,
  ) async {
    final items = kept.list?.items;
    if (items == null) return null;
    final notes = reading.seen;
    final seen = notes?[kept.url];
    final by = notes == null ? plugins : seen ?? _nobodyLooked;
    if (identical(kept.markedBy, by)) return kept.marked;
    final fresh = <int>[];
    for (var i = 0; i < items.length; i++) {
      if (reading.isDue() && !await reading.rest()) return null;
      final isNew = notes == null
          ? _isUnseen(byId[items[i].id])
          : _isNews(items[i], seen);
      if (isNew) fresh.add(i);
    }
    final old = kept.marked;
    if (old == null || !_sameInts(kept.fresh, fresh)) {
      final marked = [...items];
      for (final i in fresh) {
        if (reading.isDue() && !await reading.rest()) return null;
        marked[i] = old != null && old[i].isNew
            ? old[i]
            : items[i].withNew(true);
      }
      kept
        ..fresh = fresh
        ..marked = List.unmodifiable(marked);
    }
    kept.markedBy = by;
    return kept.marked;
  }

  /// Whether [row], an extension's, says that it is new.
  static bool _isUnseen(ExtensionPluginRecord? row) =>
      row == null || (!row.installed && row.seenAt == null);

  /// Whether [item] is new to a person who has [seen] this of its repository,
  /// null when nobody looked yet: then nothing is. What this device can't run is
  /// no news. It is the catalog's own rule.
  bool _isNews(ShelfItem item, Set<String>? seen) =>
      seen != null &&
      !seen.contains(_format.ownNameOf(item.id)) &&
      !item.marks.contains(ShelfMark.notHere);

  /// The lists kept of [rows], in their order; the very one of before while
  /// they are the same.
  _Listings _listingsOf(List<ExtensionRepository> rows) {
    final lists = [
      for (final row in rows)
        if (_kept[row.url]?.list case final list? when list.items != null)
          (url: row.url, list: list),
    ];
    final now = _listings.lists;
    var same = lists.length == now.length;
    for (var i = 0; same && i < lists.length; i++) {
      same = lists[i] == now[i];
    }
    return same ? _listings : _listings = _Listings(lists);
  }

  /// How long [_installedOf] takes for [row], in steps.
  int _stepsOf(ExtensionPluginRecord row, _Listings listings) =>
      _aRow +
      listings.stepsOf(row.id.id) +
      (_told.containsKey(row.id) ? 0 : _anItem) +
      (_addresses.containsKey(row.repositoryUrl) ? 0 : _anAddress);

  /// How long [_failureOf] takes for [row], in steps.
  int _stepsOfFault(ExtensionFailureRecord? row) => switch (row?.kind) {
    null => 0,
    ExtensionFailureKinds.load => _aFault + _someWords,
    _ => _aFault,
  };

  /// The installed [row], which [listed] tell of, with its newest [failure].
  /// [unlisted] says what it means that none does: that no repository lists it,
  /// or that it isn't known yet.
  ShelfInstalled _installedOf(
    ExtensionPluginRecord row,
    List<_Listed> listed,
    ExtensionFailureRecord? failure, {
    required bool unlisted,
  }) {
    _Listed? ours;
    if (row.repositoryUrl case final url?) {
      final own = _addressOf(url).key;
      ours = listed.where((one) => _addressOf(one.url).key == own).firstOrNull;
    }
    final source = ours ?? listed.firstOrNull;
    final offered = ours?.item.version;
    final isNewer = _format.isNewer(offered, row.installedVersion!);
    return ShelfInstalled(
      item: _itemOf(row, source?.item),
      version: row.installedVersion!,
      enabled: row.enabled,
      filesMissing: row.filesMissing,
      repository: source == null ? null : _addressOf(source.url).token,
      fromOwn: ours != null,
      listedNowhere: listed.isEmpty && unlisted,
      offered: isNewer ? offered : null,
      failure: failure == null ? null : _failureOf(failure),
    );
  }

  /// [row] as a page says it. Of one that doesn't load it has the extension's
  /// own words too.
  ShelfFailure _failureOf(ExtensionFailureRecord row) {
    final (:fault, :words) = row.kind == ExtensionFailureKinds.load
        ? loadFaultOf(row.message)
        : (fault: catalogFaultOf(row.message), words: null);
    return ShelfFailure(
      kind: row.kind,
      fault: fault,
      words: shelfText(words, max: failureWordsLength),
      attempts: row.attempts,
    );
  }

  /// Lets go of what was made for extensions that aren't installed any more,
  /// and for addresses that nothing has.
  void _forget(
    List<ExtensionRepository> rows,
    List<ShelfInstalled> installed,
    Map<ExtensionId, ExtensionPluginRecord> byId,
  ) {
    bool isGone(ExtensionId id) => !(byId[id]?.installed ?? false);
    if (_told.length > installed.length) {
      _told.removeWhere((id, _) => isGone(id));
    }
    _ofDetails.removeWhere((id, _) => isGone(id));
    final used = {
      for (final row in rows) row.url,
      for (final id in _told.keys) byId[id]?.repositoryUrl,
    };
    if (_addresses.length > used.length) {
      _addresses.removeWhere((url, _) => !used.contains(url));
    }
  }

  /// The installed ones that no list kept of [repositories] tells of, and whose
  /// details weren't read at their version yet; null when [reading] was
  /// stopped.
  Future<List<ExtensionPluginRecord>?> _untold(
    List<ExtensionRepository> repositories,
    _Reading reading,
  ) async {
    final (:plugins, failures: _) = await reading.rows();
    final listings = _listingsOf(repositories);
    final untold = <ExtensionPluginRecord>[];
    for (final row in plugins) {
      if (!row.installed) continue;
      final steps = _aRow + listings.stepsOf(row.id.id);
      if (reading.isDue(steps) && !await reading.rest()) return null;
      if (listings.of(row.id.id).isEmpty &&
          _ofDetails[row.id]?.version != row.installedVersion) {
        untold.add(row);
      }
    }
    return reading.stopped ? null : untold;
  }

  /// Reads what the installs of [rows], which no list tells of, left of them,
  /// together.
  Future<void> _readDetails(List<ExtensionPluginRecord> rows) async {
    final missing = {for (final row in rows) row.id};
    final stored = [
      for (final (row, details) in await _plugins().installedWithDetails(
        _format.system,
      ))
        if (missing.contains(row.id)) (row, details),
    ];
    final texts = [
      for (final (row, details) in stored)
        if (details != null) (row.id, details),
    ];
    var read = const <String, ShelfItem>{};
    if (texts.isNotEmpty) {
      debugDetailsRead++;
      read = await _away(() => _format.readDetails(texts));
    }
    for (final (row, _) in stored) {
      _ofDetails[row.id] = (
        version: row.installedVersion!,
        item: read[row.id.id],
      );
    }
  }

  /// What [read] answers. What it reads never throws, so a throw says that no
  /// worker could run: it is told by its type alone, for its text may quote
  /// what the worker was given.
  Future<T> _away<T>(Future<T> Function() read) async {
    try {
      return await read();
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(
        StateError(
          '${_format.system.name} shelf: no worker (${error.runtimeType})',
        ),
        stack,
      );
    }
  }

  /// The item of the installed [row], from what its repository lists,
  /// [listed], else from its details, else from the row alone, always by the
  /// row's own name: the rows are in that order, and a name that changed as a
  /// list came in would move one.
  ShelfItem _itemOf(ExtensionPluginRecord row, ShelfItem? listed) {
    final version = row.installedVersion!;
    var told = _told[row.id];
    if (told == null || told.own.version != version || told.name != row.name) {
      final ownName = _format.ownNameOf(row.id);
      final name =
          shelfText(row.name, max: 80) ??
          shelfText(ownName, max: 80) ??
          ownName;
      told = _told[row.id] = _Told(
        row.name,
        ShelfItem(
          id: row.id,
          token: shelfTokenOf(row.id.key),
          name: name,
          version: version,
          searchText: shelfSearchText(name: name, packageName: ownName),
        ),
      );
    }
    final details = _ofDetails[row.id];
    final known =
        listed ?? (details?.version == version ? details?.item : null);
    if (known == null) return told.own;
    if (identical(known, told.known)) return told.item!;
    final own = told.own;
    final asListed = listed == null ? version : known.version;
    told.known = known;
    return told.item = known.name == own.name && known.version == asListed
        ? known
        : ShelfItem(
            id: row.id,
            token: own.token,
            name: own.name,
            version: asListed,
            description: known.description,
            icon: known.icon,
            authors: known.authors,
            languages: known.languages,
            types: known.types,
            formats: known.formats,
            marks: known.marks,
            bytes: known.bytes,
            status: known.status,
            searchText: shelfSearchText(
              name: own.name,
              authors: known.authors,
              languages: known.languages,
              packageName: _format.ownNameOf(row.id),
              description: known.description,
            ),
          );
  }

  String? _nameOf(ExtensionRepository row, _Kept? kept) =>
      kept?.list?.name ?? shelfText(row.name, max: 80);

  _Address _addressOf(String url) => _addresses[url] ??= _Address(url, _format);

  static bool _sameInts(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// How many steps one turn of the isolate has, and what takes more than one: a
/// step is about as long as looking an extension up by its id.
const int _aTurn = 2000;
const int _aRow = 5;
const int _anItem = 50;
const int _anAddress = 30;
const int _aFault = 20;
const int _someWords = 50;

/// One call of [StoredShelf.read].
final class _Reading {
  _Reading(this.last, this.rows, this.goesOn);

  /// What the page shows.
  final ShelfView? last;

  /// The extensions and their failures as they are now.
  final Future<ShelfRows> Function() rows;

  /// Whether to read the next list; null for one that reads them all.
  final Future<bool> Function()? goesOn;

  /// The ones [last] says no repository lists.
  late final Set<ExtensionId> saidUnlisted = {
    for (final one in last?.installed ?? const <ShelfInstalled>[])
      if (one.listedNowhere) one.item.id,
  };

  /// What a person has seen of each repository; null for a system whose
  /// extensions' rows say it.
  Map<String, Set<String>>? seen;

  /// Whether its listener has gone.
  bool stopped = false;

  /// The addresses whose list it read.
  final Set<String> read = {};

  int _steps = 0;

  /// Counts the [steps] that come now, and says whether to [rest] before them.
  bool isDue([int steps = 1]) => (_steps += steps) > _aTurn;

  /// Lets the isolate do what waits for it. False when the reading was stopped
  /// meanwhile.
  Future<bool> rest() async {
    _steps = 0;
    await Future<void>.delayed(Duration.zero);
    return !stopped;
  }
}

/// An extension in the list of the repository at [url].
typedef _Listed = ({String url, ShelfItem item});

/// The lists kept of the active repositories, in the person's order, and which
/// of them have an extension, looked up once for each.
final class _Listings {
  _Listings(this.lists);

  final List<({String url, ShelfList list})> lists;

  final Map<String, List<_Listed>> _of = {};

  /// Where the extension of [packageName] is listed.
  List<_Listed> of(String packageName) => _of[packageName] ??= [
    for (final (:url, :list) in lists)
      if (list[packageName] case final item?) (url: url, item: item),
  ];

  /// How long [of] takes for [packageName], in steps.
  int stepsOf(String packageName) =>
      _of.containsKey(packageName) ? 0 : lists.length;
}

/// What a repository's list made.
final class _Kept {
  _Kept(this.url, this.at, this.list);

  final String url;

  /// The date the list came with ([StoredShelf._dateOf]).
  final DateTime? at;

  /// Null when it has no list, or one that won't read.
  final ShelfList? list;

  /// Which of its items are new, the items with that marked, and what said so:
  /// the plugins' rows, or what is noted of this repository.
  List<int> fresh = const [];
  List<ShelfItem>? marked;
  Object? markedBy;
}

/// What says what is new where nobody has looked yet.
const Object _nobodyLooked = 'nobody looked';

/// What was made of an installed plugin's row.
final class _Told {
  _Told(this.name, this.own);

  /// The name in the row.
  final String? name;

  /// What the row alone tells.
  final ShelfItem own;

  /// What else was known of it last, and the item made of both.
  ShelfItem? known;
  ShelfItem? item;
}

/// What an address says without its list.
final class _Address {
  _Address(this._url, this._format);

  final String _url;
  final ShelfFormat _format;

  late final String token = shelfTokenOf(_url);

  /// By which two spellings of it are one.
  late final String key = addressKeyOf(_url);

  late final String? host = _hostIn(_format.labelOf(_url));

  String? _hostIn(String label) {
    final start = '${_format.system.name}:';
    return label.startsWith(start) ? label.substring(start.length) : null;
  }
}
