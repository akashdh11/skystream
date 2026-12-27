import 'sync_client.dart';
import 'sync_space.dart';

/// The server of `server/` over a map, for tests: each of its [device]s is one
/// device's way to it. It keeps to the same rules, but for the limits on an
/// address.
final class InMemorySyncServer {
  InMemorySyncServer({required this.clock, this.tailFull = 96000});

  /// Its time.
  DateTime Function() clock;

  /// From how many letters on the log takes nothing more.
  final int tailFull;

  /// Whether nothing comes through to it.
  bool isAway = false;

  /// What it refuses everything with, or null.
  SyncRefused? refusal;

  final Map<String, _Space> _spaces = {};
  final Map<String, ({String space, String body, DateTime until})> _codes = {};

  /// What it was asked, one word each: `ask`, `make`, `add`, `copy`, `leave`,
  /// `take`, `forget`.
  final List<String> asked = [];

  /// How many spaces there are.
  int get spaces => _spaces.length;

  /// Every body that it has, as it stands there.
  Iterable<String> get bodies => [
    for (final space in _spaces.values) ...[
      ?space.copy,
      for (final one in space.tail) one.body,
    ],
    for (final code in _codes.values) code.body,
  ];

  /// Forgets what the only space was told after bundle [n], as a server does that
  /// is set back.
  void loseAfter(int n) {
    final space = _spaces.values.single;
    space.tail.removeWhere((one) => one.n > n);
    space.n = n;
    if (space.upto > n) {
      space
        ..upto = 0
        ..copy = null;
    }
  }

  /// Changes a letter in the middle of the last bundle.
  void damageLast() {
    final tail = _spaces.values.single.tail;
    final (:n, :at, :body) = tail.removeLast();
    tail.add((n: n, at: at, body: _damaged(body)));
  }

  /// The same in the copy of everything.
  void damageCopy() {
    final space = _spaces.values.single;
    space.copy = _damaged(space.copy!);
  }

  static String _damaged(String body) {
    final i = body.length ~/ 2;
    return body.replaceRange(i, i + 1, body[i] == 'A' ? 'B' : 'A');
  }

  /// The way of one device to it.
  SyncClient device() => _Way(this);
}

final class _Space {
  _Space(this.token);

  final String token;
  int n = 0;
  int upto = 0;
  String? copy;
  bool isShared = false;
  final List<SyncNews> tail = [];

  int get size => tail.fold(0, (sum, one) => sum + one.body.length);
}

final class _Way implements SyncClient {
  _Way(this._server);

  final InMemorySyncServer _server;

  SyncAnswer? get _closed =>
      _server.isAway ? const SyncUnreachable() : _server.refusal;

  @override
  void giveUp() {}

  @override
  Future<SyncAnswer> ask(
    SyncSpace space, {
    required int after,
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  }) async {
    _server.asked.add(switch ((make, add, copy)) {
      (true, _, _) => 'make',
      (_, String _, _) => 'add',
      (_, _, (upto: _, body: _)) => 'copy',
      _ => 'ask',
    });
    await Future<void>.delayed(Duration.zero);
    if (_closed case final closed?) return closed;
    if (make) _server._spaces.putIfAbsent(space.id, () => _Space(space.token));
    final here = _server._spaces[space.id];
    if (here == null || here.token != space.token) {
      return const SyncRefused(SyncRefusal.gone);
    }
    var knows = after;
    int? own;
    var isKept = false;
    SyncRefusal? why;
    if (copy case (:final upto, :final body)) {
      if (!here.isShared && body.length > kSyncMostPart) {
        why = SyncRefusal.alone;
      } else if (body.length > kSyncMostPart * kSyncMostParts) {
        return const SyncRefused(SyncRefusal.closed);
      } else if (here.n >= upto && (here.upto < upto || here.n == 0)) {
        here.tail.removeWhere((one) => one.n <= upto);
        if (here.n == 0) here.n = 1;
        here
          ..upto = upto == 0 ? 1 : upto
          ..copy = body;
        isKept = true;
        if (here.upto > knows) knows = here.upto;
      } else if (here.copy == null) {
        why = SyncRefusal.pack;
      }
    }
    if (add != null) {
      if (add.length > kSyncMostAdd) {
        return const SyncRefused(SyncRefusal.closed);
      } else if (here.size >= _server.tailFull) {
        why = SyncRefusal.pack;
      } else {
        own = ++here.n;
        here.tail.add((n: here.n, at: _server.clock(), body: add));
      }
    }
    final told = SyncTold(
      now: _server.clock(),
      n: here.n,
      news: [
        for (final one in here.tail)
          if (one.n > knows && one.n != own) one,
      ],
      copy: switch (here.copy) {
        final body? when knows < here.upto => (upto: here.upto, body: body),
        _ => null,
      },
      isAlone: !here.isShared,
      shallPack: here.size >= _server.tailFull ~/ 2,
      isKept: isKept,
    );
    return why == null ? told : SyncRefused(why, told: told);
  }

  @override
  Future<SyncAnswer?> leave(SyncSpace space, String id, String body) async {
    _server.asked.add('leave');
    if (_closed case final closed?) return closed;
    if (!_server._spaces.containsKey(space.id)) {
      return const SyncRefused(SyncRefusal.gone);
    }
    if (_server._codes.containsKey(id)) {
      return const SyncRefused(SyncRefusal.taken);
    }
    _server._codes[id] = (
      space: space.id,
      body: body,
      until: _server.clock().add(const Duration(minutes: 10)),
    );
    return null;
  }

  @override
  Future<(String?, SyncAnswer?)> take(String id) async {
    _server.asked.add('take');
    if (_closed case final closed?) return (null, closed);
    final code = _server._codes.remove(id);
    if (code == null || !code.until.isAfter(_server.clock())) {
      return (null, const SyncRefused(SyncRefusal.unknown));
    }
    _server._spaces[code.space]?.isShared = true;
    return (code.body, null);
  }

  @override
  Future<SyncAnswer?> forget(SyncSpace space) async {
    _server.asked.add('forget');
    if (_closed case final closed?) return closed;
    return _server._spaces.remove(space.id) == null
        ? const SyncRefused(SyncRefusal.gone)
        : null;
  }
}
