import 'dart:async' show StreamSubscription, unawaited;

import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionRepository, ExtensionRepositoryStore, PrefKeys, Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionLog,
        StremioAddon,
        StremioBuiltIns,
        StremioHelp,
        StremioRuntime;
import 'package:skystream/app/extensions/runtime_join.dart';
import 'package:skystream/common/riverpod/provider_failure.dart';

/// What the join makes of Stremio's rows: the add-ons the runtime takes, and
/// whether OpenSubtitles v3 helps them.
typedef _Read = ({List<StremioAddon> addons, bool subtitles});

/// The app's side of one Stremio runtime, from start-up's
/// [StremioJoin.attach] to its [StremioJoin.dispose] (plan 2G-7): the
/// person's installed add-ons, registered on it as they change, and which of
/// the two built-in add-ons may help them (6G-R7).
///
/// - **Each change** of Stremio's rows in the store (an add-on installed,
///   removed, switched, moved, or its listing refreshed) reads the `addon`
///   rows with their listings, in one query and in order, makes add-ons of
///   them off the UI isolate when they are large ([StremioAddon.readAll]),
///   and registers the active ones ([StremioRuntime.setAddons]).
/// - **OpenSubtitles v3 helps** while the person has no row of it, or an
///   active one that is on: switched off is off, and removed is removed. A
///   copy at another address is a row of it too, by its manifest's id.
/// - **Cinemeta helps** as its own setting says
///   ([PrefKeys.stremioCinemetaHelps]), whatever its row says: the row's
///   switch is for its catalogs. A change of the setting registers the
///   add-ons the join has again, and reads nothing.
/// - **The rows are followed** as [RepositoryRowsFollower] follows them, the
///   follower Nuvio's join shares: a change that alters none of the rows'
///   url, kind, state, switch, position or `lastUpdatedAt` reads nothing, so
///   **a writer that changes a listing must change that time with it**
///   (Ruling 2G-32); and a newer change makes an older read's result stale, so
///   the order the changes came in is the order they take effect in.
/// - **A read that fails** is warned of by its error's type, and the runtime
///   keeps the add-ons it has.
///
/// Start-up attaches one to each runtime it joins, and disposes it when the
/// runtime is built again and when start-up goes. Its log lines carry labels
/// and error types alone.
final class StremioJoin implements RuntimeJoin<StremioRuntime> {
  StremioJoin._(
    this.runtime,
    ExtensionRepositoryStore Function() store,
    Preferences preferences,
    this._log,
  ) : _cinemetaHelps = preferences.peek(PrefKeys.stremioCinemetaHelps) {
    _rows = RepositoryRowsFollower<_Read>(
      ExtensionSystem.stremio,
      store: store,
      read: _readOf,
      register: (read) {
        _last = read;
        _register();
      },
      failed: _warn,
    );
    try {
      // It says the setting as it stands first, which is no change.
      _setting = preferences.watch(PrefKeys.stremioCinemetaHelps).listen((on) {
        if (on == _cinemetaHelps) return;
        _cinemetaHelps = on;
        _register();
      });
    } on Object {
      // Not attached after all: the rows are let go.
      unawaited(_rows.dispose());
      rethrow;
    }
  }

  /// Attaches to [runtime]: it follows [store]'s Stremio rows, registering
  /// the active add-ons on [runtime], and Cinemeta's setting in
  /// [preferences]. [store] is read where it is used. [log] takes the lines.
  static StremioJoin attach(
    StremioRuntime runtime, {
    required ExtensionRepositoryStore Function() store,
    required Preferences Function() preferences,
    required ExtensionLog log,
  }) => StremioJoin._(runtime, store, preferences(), log);

  @override
  final StremioRuntime runtime;
  final ExtensionLog _log;

  late final RepositoryRowsFollower<_Read> _rows;
  late final StreamSubscription<Object?> _setting;
  bool _cinemetaHelps;

  /// What the last read made, or null before the first has landed: until then
  /// nobody knows what is installed.
  _Read? _last;

  /// Stops following the rows and the setting. A read already running then
  /// registers nothing. A second call does nothing.
  @override
  Future<void> dispose() => Future.wait([_rows.dispose(), _setting.cancel()]);

  /// Hands the last read's add-ons over, with who helps them now.
  void _register() {
    final last = _last;
    if (last == null) return;
    runtime.setAddons(
      last.addons,
      help: StremioHelp(details: _cinemetaHelps, subtitles: last.subtitles),
    );
  }

  /// The active `addon` rows of [rows], as add-ons, and whether the rows of
  /// every state leave OpenSubtitles v3 its help. A removed row counts, at the
  /// built-in's address or with its manifest: it says that the person wants
  /// none of it, unless an active one says otherwise.
  Future<_Read> _readOf(List<RepositoryRowRead> rows) async {
    final kept = [
      for (final read in rows)
        if (read.row.kind == ExtensionRepository.addonKind) read,
    ];
    final read = await StremioAddon.readAll([
      for (final (:row, :listingJson) in kept)
        (url: row.url, enabled: row.enabled, listing: listingJson),
    ], log: _log);
    final addons = <StremioAddon>[];
    var noRow = true;
    var on = false;
    for (final (i, addon) in read.indexed) {
      final active = kept[i].row.state == ExtensionRepository.activeState;
      if (active) addons.add(addon);
      if (identical(StremioBuiltIns.of(addon), StremioBuiltIns.openSubtitles)) {
        noRow = false;
        on = on || (active && addon.enabled);
      }
    }
    return (addons: addons, subtitles: noRow || on);
  }

  void _warn(Object error) {
    try {
      _log(
        'Stremio add-ons could not be read '
        '(${providerFailureCause(error).runtimeType})',
        warning: true,
      );
    } on Object {
      // A log that throws must not stop the join.
    }
  }
}
