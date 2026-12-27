/// What the joins share (plans 2G-7, 2E-7 and 2H-5, Rulings 2E-62 and 2H-35):
/// the join start-up holds of a runtime ([RuntimeJoin]), and the follower of
/// a system's rows ([RowsFollower]) that registers what it makes of them on
/// it: Stremio's and Nuvio's follow their repository rows
/// ([RepositoryRowsFollower]), SkyStream's its plugin rows. A fix to the
/// generation rule, or to how a failed read is told, is made here, once, for
/// all of them. So is a fix to the `load` rows SkyStream's and CloudStream's
/// joins keep of their own ([JoinLoadRows], plan 2J).
library;

import 'dart:async' show StreamSubscription, unawaited;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureKinds,
        ExtensionFailureRecord,
        ExtensionFailureStore,
        ExtensionRepository,
        ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        ExtensionLog,
        ExtensionRuntime,
        catalogMessageOf,
        storedLoadFault;
import 'package:skystream/common/riverpod/provider_failure.dart';

/// The app's side of one runtime, as start-up holds it from the join's
/// attach to its [dispose]: `StremioJoin` and `NuvioJoin`.
abstract interface class RuntimeJoin<R extends ExtensionRuntime> {
  /// The runtime it registers on.
  R get runtime;

  /// Stops following: nothing more is registered on [runtime]. A second
  /// call does nothing.
  Future<void> dispose();
}

/// One system's rows, followed for a join, which registers what it makes of
/// them on its runtime.
///
/// - **A change** is an emission of the watch whose key ([keyOf], one entry a
///   row, compared in order) differs from the last one read. It fetches what
///   the join reads ([fetch]: one query), makes what the runtime takes of it
///   ([read]: off the UI isolate where that is heavy), and registers that
///   ([register]).
/// - **An emission whose key is the last one read** (a write to rows the key
///   leaves out, or one that changes nothing) reads nothing.
/// - **A newer change** makes an older read stale at each of its steps: once
///   its fetch is back, and once what the runtime takes is made. Its result is
///   dropped, and a failure of it is neither told nor kept, so the order the
///   changes came in is the order they take effect in.
/// - **A read that fails** is told ([failed]), and the next emission reads
///   again, even one like the change that failed. An error of the watch is
///   told so too.
/// - **So does the next one after a read that left a row out** ([isWhole]): a
///   download that mends such a row may leave its version and its repository as
///   they were, so that the key says nothing of it (plan 6C-7).
final class RowsFollower<Row, Key, Fetched, Made> {
  /// Follows the rows [watch] gives, which is called once, now, until
  /// [dispose]. A [watch] that throws throws here: nothing is followed.
  RowsFollower({
    required Stream<List<Row>> Function() watch,
    required List<Key> Function(List<Row> rows) keyOf,
    required Future<Fetched> Function() fetch,
    required Future<Made> Function(Fetched fetched) read,
    required void Function(Made made) register,
    required void Function(Object error) failed,
    bool Function(Made made)? isWhole,
  }) : _keyOf = keyOf,
       _fetch = fetch,
       _read = read,
       _register = register,
       _failed = failed,
       _isWhole = isWhole {
    _subscription = watch().listen((rows) {
      final key = _keyOf(rows);
      if (_sameKey(key, _lastKey)) return;
      _lastKey = key;
      unawaited(_readAndRegister());
    }, onError: (Object error, StackTrace _) => _fail(error));
  }

  final List<Key> Function(List<Row> rows) _keyOf;
  final Future<Fetched> Function() _fetch;
  final Future<Made> Function(Fetched fetched) _read;
  final void Function(Made made) _register;
  final void Function(Object error) _failed;
  final bool Function(Made made)? _isWhole;

  late final StreamSubscription<Object?> _subscription;

  /// The key of the last emission read: null until one is read, and after a
  /// read that failed or left a row out, so the next emission reads again.
  List<Key>? _lastKey;

  /// The newest change's number: a read that is not it is stale.
  int _generation = 0;
  bool _disposed = false;

  bool _sameKey(List<Key> a, List<Key>? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Stops following. A read already running then registers nothing, and
  /// its failure is not told. A second call does nothing.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _subscription.cancel();
  }

  Future<void> _readAndRegister() async {
    final generation = ++_generation;
    try {
      final fetched = await _fetch();
      if (_stale(generation)) return;
      final made = await _read(fetched);
      if (_stale(generation)) return;
      _register(made);
      if (_isWhole?.call(made) == false) _lastKey = null;
    } on Object catch (error) {
      if (_stale(generation)) return;
      _fail(error);
    }
  }

  bool _stale(int generation) => _disposed || generation != _generation;

  void _fail(Object error) {
    if (_disposed) return;
    _lastKey = null;
    _failed(error);
  }
}

/// One repository row and its listing, as
/// [ExtensionRepositoryStore.withListings] reads them.
typedef RepositoryRowRead = ({ExtensionRepository row, String? listingJson});

/// What a follower compares of a row: its url, kind, state, switch, position
/// and when its listing last changed.
typedef _RowKey = (String, String, String, bool, int, DateTime?);

/// One system's repository rows, followed for a join, which registers what
/// it makes of them on its runtime: Stremio's and Nuvio's, on [RowsFollower].
///
/// - **Each change** of the system's rows in the store reads them with their
///   listings, in one query and in order. The join makes of them what its
///   runtime takes (parsing off the UI isolate), and registers it.
/// - **A change that alters none of the rows' url, kind, state, switch,
///   position or `lastUpdatedAt`** (another system's rows written, say) reads
///   nothing. Nor does a check that found nothing new: a pass writes each
///   repository's by itself (plan 6C-3), and reading them all again each time
///   would cost their number squared. The listing itself is not compared, so
///   **a writer that changes a listing must change the row's `lastUpdatedAt`
///   with it**: one written with the time its row already holds, or with none,
///   is never read (Ruling 2G-32, narrower since plan 6C-3). A row that v2 left
///   has no such time until its listing first changes. In debug builds the
///   store stops a write that forgets it (plan 6G-3a).
/// - **A newer change** makes an older read stale at each of its steps: once
///   its query is back, and once the join has made what the runtime takes.
///   Its result is dropped, and a failure of it is neither told nor kept, so
///   the order the changes came in is the order they take effect in.
/// - **A read that fails** is told to the join, which warns of it, and the
///   next change reads again, even one like the change that failed.
final class RepositoryRowsFollower<T> {
  /// Follows [system]'s rows in [store], which is read where it is used,
  /// until [dispose]. Each read's rows go to [read], and what it makes of
  /// them to [register]. A read that fails goes to [failed].
  ///
  /// A [store] whose watch throws throws here: nothing is followed.
  RepositoryRowsFollower(
    ExtensionSystem system, {
    required ExtensionRepositoryStore Function() store,
    required Future<T> Function(List<RepositoryRowRead> rows) read,
    required void Function(T read) register,
    required void Function(Object error) failed,
  }) : _rows = RowsFollower(
         watch: () => store().watch(system),
         keyOf: _keyOf,
         fetch: () => store().withListings(system),
         read: read,
         register: register,
         failed: failed,
       );

  final RowsFollower<ExtensionRepository, _RowKey, List<RepositoryRowRead>, T>
  _rows;

  static List<_RowKey> _keyOf(List<ExtensionRepository> rows) => [
    for (final row in rows)
      (
        row.url,
        row.kind,
        row.state,
        row.enabled,
        row.position,
        row.lastUpdatedAt,
      ),
  ];

  /// Stops following. A read already running then registers nothing, and
  /// its failure is not told. A second call does nothing.
  Future<void> dispose() => _rows.dispose();
}

/// What a join's log says when one of its `load` rows' steps fails, each line
/// followed by the error's type: the read of the rows, and the write or the
/// clear of a plugin's row.
typedef LoadRowLines = ({
  String readFailed,
  String Function(ExtensionId id) notWritten,
  String Function(ExtensionId id) notCleared,
});

/// The `load` rows a join keeps of its own (plan 2J-5; Ruling 2J-23, M10;
/// Ruling 2J-25, C-M6; Ruling 2J-39 (2)), in its own words
/// ([detailsUnreadable]), so the searchable-providers view reads a row whose
/// details the join can't read as failed, not pending for good.
/// SkyStream's and CloudStream's joins share it (the final review's M4), so a
/// fix to the rule reaches both.
///
/// - **One read's rows** ([keep]), as the failure store holds them then: each
///   enabled row the read left out gets a `load` row in the join's words,
///   unless it has one; each plugin the read registered loses a `load` row in
///   those words, whether this join wrote it or one of an earlier run did. A
///   `load` row in other words, a runtime's, stays: that it is registered says
///   nothing of its load (Ruling 2J-4), and the runtime clears it once it
///   loads.
/// - **One after another** ([queue]): each read's writes run after the last
///   read's, the first once [after], the replaced join's detach, is done
///   (Ruling 2J-40). A join queues its other writes on the same queue, and
///   [written] is done once the last of them has landed.
/// - **Never after [close]**: nothing is written or cleared, and nothing
///   warned of, from then on. A step that fails is warned of as [lines] say,
///   by the error's type alone, and the next goes on. It never throws: the
///   next read's rows wait for it.
final class JoinLoadRows {
  /// The `load` rows of [system], in the store [failures] gives, read where
  /// it is used. [log] takes the warnings, as [lines] word them. Its first
  /// writes wait for [after], whose failure is no matter.
  JoinLoadRows(
    this._system, {
    required ExtensionFailureStore Function() failures,
    required ExtensionLog log,
    required LoadRowLines lines,
    Future<void>? after,
  }) : _failures = failures,
       _log = log,
       _lines = lines,
       _queue =
           after?.then<void>((_) {}, onError: (Object _) {}) ?? Future.value();

  /// The message of the `load` row a join writes for a row whose details it
  /// cannot read: its own words, which tell its rows from a runtime's.
  static const String detailsUnreadable = 'its details could not be read';

  /// [detailsUnreadable] as a row keeps it: what its install left is damaged,
  /// and another download mends it.
  static final String _stored = storedLoadFault(
    CatalogFaultCode.badDownload,
    detailsUnreadable,
  );

  final ExtensionSystem _system;
  final ExtensionFailureStore Function() _failures;
  final ExtensionLog _log;
  final LoadRowLines _lines;

  /// The writes queued so far, one after another.
  Future<void> _queue;

  bool _closed = false;

  /// Done once every write queued so far has landed. It never fails.
  Future<void> get written => _queue;

  /// Queues [write] after the writes queued so far. [write] must not throw.
  void queue(Future<void> Function() write) =>
      _queue = _queue.then((_) => write());

  /// Writes nothing more from now on: the join is disposed.
  void close() => _closed = true;

  /// Keeps the `load` rows of one read now: each of [skipped], an enabled row
  /// the read left out, gets one in the join's words unless it has one; each
  /// of [registered] loses one in those words. Gives the `load` rows' words, an
  /// older version's rows too (`catalogMessageOf`), by plugin, as it read them,
  /// or null when it kept nothing: nothing to
  /// keep, the read of the rows failed, or the join closed meanwhile. A join
  /// runs it through [queue].
  Future<Map<ExtensionId, String>?> keep(
    List<ExtensionId> skipped,
    Set<ExtensionId> registered,
  ) async {
    if (_closed || (skipped.isEmpty && registered.isEmpty)) return null;
    final ExtensionFailureStore failures;
    final List<ExtensionFailureRecord> rows;
    try {
      failures = _failures();
      rows = await failures.list(system: _system);
    } on Object catch (error) {
      if (!_closed) _warn(_lines.readFailed, error);
      return null;
    }
    final messages = {
      for (final row in rows)
        if (row.kind == ExtensionFailureKinds.load)
          row.id: catalogMessageOf(row.message),
    };
    for (final id in skipped) {
      if (_closed) return null;
      if (messages.containsKey(id)) continue;
      await _write(
        () => failures.record(id, ExtensionFailureKinds.load, _stored),
        _lines.notWritten(id),
      );
    }
    for (final id in registered) {
      if (_closed) return null;
      if (messages[id] != detailsUnreadable) continue;
      await _write(
        () => failures.clear(id, kind: ExtensionFailureKinds.load),
        _lines.notCleared(id),
      );
    }
    return messages;
  }

  /// Runs [write] on the failure store; its failure is warned of as
  /// [failed], while the join stands.
  Future<void> _write(Future<void> Function() write, String failed) async {
    try {
      await write();
    } on Object catch (error) {
      if (_closed) return;
      _warn(failed, error);
    }
  }

  /// Warns of [line], with [error]'s type.
  void _warn(String line, Object error) {
    try {
      _log('$line (${providerFailureCause(error).runtimeType})', warning: true);
    } on Object {
      // A log that throws must not stop the join.
    }
  }
}
