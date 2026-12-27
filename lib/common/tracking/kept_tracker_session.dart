import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_data/sky_data.dart'
    show
        AppSecrets,
        MetadataCancelled,
        SecureStore,
        SecureStorePress,
        TrackerEnded,
        TrackerFailure,
        TrackerOffline,
        TrackerRefused,
        TrackerTokens,
        TrackerUnreadable;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_marks.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// How long before its end a token is renewed.
const Duration kTrackerRenewAhead = Duration(minutes: 10);

/// How old a renewal may be before the round asks for the next one (Ruling
/// 6E-R3).
const Duration kTrackerRenewEvery = Duration(days: 7);

/// What is one service's own in a sign-in: the names its secrets lie under, and
/// what its client can do for them.
final class TrackerLink {
  const TrackerLink({
    required this.accessName,
    this.refreshName,
    this.expiryName,
    this.renew,
    this.revoke,
    this.fromOldApp,
  });

  /// The secure store's names for the token, the renewal token, and the token's
  /// end in milliseconds. A service without one of the last two has no name.
  final String accessName;
  final String? refreshName;
  final String? expiryName;

  /// Renews with a renewal token. Null where a sign-in can't be renewed.
  final Future<TrackerTokens> Function(String refresh)? renew;

  /// Tells the service to forget a session. Null where it has no way to.
  final Future<void> Function(TrackerAccess access)? revoke;

  /// Whether the service's old app issued a token that comes without a renewal
  /// token. Null where there is one app.
  final bool Function(String access)? fromOldApp;
}

/// The looks for v2's sign-ins, one at a time over all the services.
///
/// A store that refuses one of them is locked, and would refuse the others too,
/// or ask the person about each: the first refusal ends the looking for this
/// launch (Ruling 6E-R2). A press starts it again. A sign-in in a plain copy is
/// found all the same, since the store isn't asked for it.
final class TrackerLooking {
  bool _over = false;
  final _turns = _Turns();

  /// Runs [look] when its turn comes, and not once the looking is over, unless
  /// somebody [pressed] for it.
  Future<void> run(Future<void> Function() look, {required bool pressed}) =>
      _turns.take(() async {
        if (_over && !pressed) return;
        try {
          await look();
          _over = false;
        } on Object catch (error) {
          _over = true;
          talker.warning(
            'The trackers: the secure store does not say who is signed in '
            '(${error.runtimeType})',
          );
        }
      });
}

/// The tokens of a sign-in, as the store holds them. The renewal token goes
/// with the session, so a new pair without one keeps the old one.
final class _Pair {
  const _Pair({
    this.access,
    this.refresh,
    this.expiresAt,
    this.keptBack = false,
  });

  final String? access;
  final String? refresh;
  final DateTime? expiresAt;

  /// Whether the store wouldn't say if there is a renewal token.
  final bool keptBack;

  /// Whether its end has come, or comes within [ahead].
  bool endsWithin(Duration ahead) {
    final end = expiresAt;
    return end != null && !clock.now().isBefore(end.subtract(ahead));
  }
}

/// A [TrackerSession] whose tokens lie in the app's secure store and whose
/// marks lie in its database.
///
/// Three rules hold every order of events together:
///
/// - **The number** ([signIn]) goes up with each sign-in and sign-out, before
///   anything else happens. Whatever waited for something looks at it again
///   before it changes anything, and an answer to an earlier number changes
///   nothing.
/// - **One renewal at a time,** which every caller joins and none can stop. The
///   new pair counts from the moment it is there; nobody waits for the store.
/// - **The store is asked one thing after another** ([_turns]), so a sign-out's
///   deletions come after a write that is on its way, and a new sign-in's writes
///   after those. A pair is written in the order renewal token, end, token, and
///   the marks last: whenever the app is killed, the next launch finds a pair
///   that still renews, or nobody signed in. The [owner] of the last sign-in is
///   off the disk before any of it, whatever became of that sign-in: no launch
///   ever finds one person's token beside another one's name.
final class KeptTrackerSession implements TrackerSession {
  /// [service]'s sign-in, as [marks] and [secrets] keep it. [looking] is the
  /// one of all the sessions, and [appVersion] the version of this build.
  /// [dropReports] forgets what waits to be sent to the service, and [askOwner]
  /// has it asked whose the sign-in is ([learnOwner]).
  KeptTrackerSession(
    this.service, {
    required TrackerLink link,
    required this.marks,
    required this._secrets,
    required this._looking,
    required this._appVersion,
    required this._dropReports,
    required this._askOwner,
  }) : _link = link;

  final SignInService service;
  final TrackerMarks marks;
  final TrackerLink _link;
  final SecureStore _secrets;
  final TrackerLooking _looking;
  final Future<String> Function() _appVersion;
  final Future<void> Function() _dropReports;
  final Future<void> Function() _askOwner;

  int _signIn = 0;

  /// The newest pair, once it was loaded, renewed or signed in with.
  _Pair? _pair;
  bool _stuck = false;

  /// The token that the service refused while the store kept back whether there
  /// is a renewal token. The service isn't asked with it again.
  String? _refused;
  Future<_Pair>? _loading;
  Future<_Pair>? _renewing;

  /// What [learnOwner] has learned, which the marks may not have yet.
  String? _owner;
  Future<void>? _learning;
  final _turns = _Turns();
  final Set<void Function()> _listeners = {};

  @override
  int get signIn => _signIn;

  /// Whether a new sign-in is being written over the one there was, or may have
  /// been. For that moment the marks say that nobody is signed in.
  bool _isReplacing = false;

  @override
  TrackerAccount get account =>
      _isReplacing && marks.account == TrackerMark.none
      ? TrackerAccount.unknown
      : _marked;

  /// How the sign-in stands by the marks.
  TrackerAccount get _marked {
    if (!marks.readable) return TrackerAccount.unknown;
    return switch (marks.account) {
      TrackerMark.connected =>
        _stuck ? TrackerAccount.stuck : TrackerAccount.connected,
      TrackerMark.ended || TrackerMark.told => TrackerAccount.ended,
      TrackerMark.none || TrackerMark.left => TrackerAccount.notConnected,
      null =>
        marks.mayComeFromV2
            ? TrackerAccount.unknown
            : TrackerAccount.notConnected,
    };
  }

  @override
  void Function() listen(void Function() changed) {
    // A closure of its own, so that one function can listen twice.
    void listener() => changed();
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  /// Nobody hears of a change any more. What is on its way still lands in the
  /// stores: a renewed pair must not be lost because the app closes.
  void close() => _listeners.clear();

  // -- A request ---------------------------------------------------------------

  @override
  Future<T> call<T>(
    Future<T> Function(TrackerAccess access) send, {
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) throw const MetadataCancelled();
    final at = _signIn;
    var pair = await _unlessCancelled(_ready(at), cancelToken);
    for (var again = false; ; again = true) {
      _expect(at);
      final T answer;
      try {
        answer = await send(_accessOf(pair));
      } on TrackerRefused {
        if (again) rethrow;
        pair = await _unlessCancelled(_afterRefusal(pair, at), cancelToken);
        continue;
      }
      _expect(at);
      return answer;
    }
  }

  /// A pair to ask with, renewed in time.
  Future<_Pair> _ready(int at) async {
    if (_marked == TrackerAccount.unknown) {
      await look();
      _expect(at);
    }
    _expectConnected();
    final pair = _pair ?? await _load();
    _expect(at);
    if (pair.access != null && !pair.endsWithin(kTrackerRenewAhead)) {
      return pair;
    }
    // One that can't be renewed is sent as it is: the service has the word.
    if (!_canRenew(pair)) return pair;
    try {
      return await _renew(pair);
    } on TrackerEnded {
      rethrow;
    } on TrackerFailure {
      if (pair.access == null || pair.endsWithin(Duration.zero)) rethrow;
      return pair;
    }
  }

  /// What to try after the service refused [refused]: the pair that somebody
  /// renewed since, or one renewed now. While the store keeps back whether there
  /// is a renewal token, the sign-in waits for it and hasn't ended.
  Future<_Pair> _afterRefusal(_Pair refused, int at) async {
    _expect(at);
    _expectConnected();
    var pair = _pair ?? refused;
    if (pair.keptBack && pair.access == refused.access) {
      // The store may say by now whether there is a renewal token.
      _refused = await _neverRenewed(refused) ? null : refused.access;
      _expect(at);
      pair = await _load();
      _expect(at);
    }
    if (pair.access != null && pair.access != refused.access) return pair;
    if (_canRenew(pair)) return _renew(pair);
    if (_waitsForRenewal(pair)) _beStuck('it keeps back the renewal');
    _end();
    throw const TrackerEnded();
  }

  /// Goes on only while the sign-in with the number [at] is the one there is.
  void _expect(int at) {
    if (at != _signIn) throw const TrackerRefused();
  }

  void _expectConnected() => switch (_marked) {
    TrackerAccount.connected || TrackerAccount.stuck => null,
    TrackerAccount.notConnected => throw const TrackerRefused(),
    TrackerAccount.ended => throw const TrackerEnded(),
    TrackerAccount.unknown => throw const TrackerOffline(),
  };

  bool _canRenew(_Pair pair) => _link.renew != null && pair.refresh != null;

  /// Whether [pair] is one that only its renewal token can help, which the store
  /// keeps back.
  bool _waitsForRenewal(_Pair pair) => pair.keptBack && pair.access == _refused;

  /// Whether [pair], whose renewal token the store keeps back, has none: Simkl's
  /// old app gave none, and beside a token in a plain copy there would be a copy
  /// of it.
  Future<bool> _neverRenewed(_Pair pair) async =>
      _link.renew == null ||
      (_link.fromOldApp?.call(pair.access!) ?? false) ||
      await _copied();

  TrackerAccess _accessOf(_Pair pair) {
    final access = pair.access!;
    final old =
        pair.refresh == null && (_link.fromOldApp?.call(access) ?? false);
    return TrackerAccess(access, old: old);
  }

  /// [work], unless [cancelToken] is cancelled first. [work] itself goes on.
  static Future<T> _unlessCancelled<T>(
    Future<T> work,
    CancelToken? cancelToken,
  ) {
    if (cancelToken == null) return work;
    return Future.any([
      work,
      cancelToken.whenCancel.then((_) => throw const MetadataCancelled()),
    ]);
  }

  // -- Finding the tokens ------------------------------------------------------

  @override
  Future<TrackerAccount> look({bool pressed = false}) async {
    if (pressed) _secrets.askAgain();
    if (marks.readable && _marked == TrackerAccount.unknown) {
      await (await _copied()
          ? _logged('the look at a plain copy', _lookOnce)
          : _looking.run(_lookOnce, pressed: pressed));
    } else if (pressed && account == TrackerAccount.stuck) {
      try {
        await _load();
      } on TrackerFailure {
        // Still stuck, or ended: the account says it.
      }
    }
    return account;
  }

  /// Whether the token lies in a plain copy (Ruling 6E-R5), so that the store
  /// isn't asked for it. On every Mac that is where v2 left it, and there the
  /// first service nobody uses would end the looking for the others.
  Future<bool> _copied() async {
    final secrets = _secrets;
    return secrets is AppSecrets && await secrets.copied(_link.accessName);
  }

  /// One look for v2's sign-in, by the token's name alone. It leaves a mark,
  /// whatever it finds.
  Future<void> _lookOnce() async {
    if (_marked != TrackerAccount.unknown) return;
    final at = _signIn;
    final access = await _secret(_link.accessName);
    if (at != _signIn) return;
    unawaited(
      marks.setAccount(
        access == null ? TrackerMark.none : TrackerMark.connected,
      ),
    );
    _changed();
  }

  /// Loads the pair from the store, one time for all who wait for it.
  Future<_Pair> _load() {
    final running = _loading;
    if (running != null) return running;
    late final Future<_Pair> loading;
    loading = _loadNow().whenComplete(() {
      if (identical(_loading, loading)) _loading = null;
    });
    return _loading = loading;
  }

  Future<_Pair> _loadNow() async {
    final at = _signIn;
    final _Pair pair;
    try {
      pair = await _turns.take(_stored);
    } on Object catch (error) {
      _expect(at);
      _beStuck('${error.runtimeType}');
    }
    _expect(at);
    if (pair.access == null && !_canRenew(pair)) {
      // Connected, and the store holds nothing: a phone set up from another
      // one's backup, or a key ring that lost its values.
      _end();
      throw const TrackerEnded();
    }
    if (_waitsForRenewal(pair)) _beStuck('it keeps back the renewal');
    _pair = pair;
    if (_stuck) {
      _stuck = false;
      _changed();
    }
    return pair;
  }

  /// The store doesn't give what the next request needs, for the reason [why].
  /// Each request asks it again, and the sign-in is well as soon as it answers.
  Never _beStuck(String why) {
    _pair = null;
    if (!_stuck) {
      _stuck = true;
      talker.warning(
        '${service.title}: the token could not be read '
        '($why)',
      );
      _changed();
    }
    throw const TrackerOffline();
  }

  /// The pair as the store holds it.
  ///
  /// One that has a token is good without the rest: a store that refuses every
  /// call, as every Mac's does, has the token in a plain copy, and for a renewal
  /// token that v2 never had it has only its refusal.
  Future<_Pair> _stored() async {
    final access = await _secret(_link.accessName);
    String? refresh;
    int? expiry;
    var keptBack = false;
    try {
      refresh = await _secret(_link.refreshName);
      expiry = int.tryParse(await _secret(_link.expiryName) ?? '');
    } on Object {
      if (access == null && refresh == null) rethrow;
      keptBack = refresh == null;
    }
    return _Pair(
      access: access,
      refresh: refresh,
      expiresAt: expiry == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expiry),
      keptBack: keptBack,
    );
  }

  /// The value of [name], null when there is none or nothing in it.
  Future<String?> _secret(String? name) async {
    if (name == null) return null;
    final value = (await _secrets.read(name))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  // -- Renewing ----------------------------------------------------------------

  /// Renews [pair], or waits for the renewal that is on its way.
  Future<_Pair> _renew(_Pair pair) {
    final running = _renewing;
    if (running != null) return running;
    late final Future<_Pair> renewing;
    renewing = _renewNow(pair).whenComplete(() {
      if (identical(_renewing, renewing)) _renewing = null;
    });
    // Everybody who waited may have gone.
    renewing.ignore();
    return _renewing = renewing;
  }

  Future<_Pair> _renewNow(_Pair pair) async {
    final at = _signIn;
    final TrackerTokens tokens;
    try {
      tokens = await _link.renew!(pair.refresh!);
    } on TrackerEnded {
      _expect(at);
      _end();
      rethrow;
    }
    final fresh = _Pair(
      access: tokens.access,
      refresh: tokens.refresh ?? pair.refresh,
      expiresAt: tokens.expiresAt,
    );
    if (at != _signIn) {
      // Signed out while the service made a new pair. Nobody holds it.
      _tellService(fresh);
      throw const TrackerRefused();
    }
    _pair = fresh;
    final came = clock.now();
    unawaited(_logged('a renewed token', () => _keep(fresh, at: came)));
    return fresh;
  }

  /// Puts [pair] into the store, and then into the marks that it came [at] and
  /// that somebody is signed in. It stops as soon as there is a newer pair, or
  /// none.
  Future<void> _keep(_Pair pair, {required DateTime at}) =>
      _turns.take(() async {
        for (final (name, value) in [
          (_link.refreshName, pair.refresh),
          (_link.expiryName, pair.expiresAt?.millisecondsSinceEpoch.toString()),
          (_link.accessName, pair.access),
        ]) {
          if (!identical(_pair, pair)) return;
          if (name == null) continue;
          await (value == null
              ? _secrets.delete(name)
              : _secrets.write(name, value));
        }
        if (!identical(_pair, pair)) return;
        final before = account;
        final marked = [
          marks.setRenewed(at),
          marks.setEndedIn(null),
          marks.setAccount(TrackerMark.connected),
        ];
        if (account != before) _changed();
        await Future.wait(marked);
      });

  /// The service's own word, or an empty store, has ended the sign-in. What is
  /// in the store stays there, for one more try after the app's next update.
  void _end() {
    _pair = null;
    _stuck = false;
    if (account != TrackerAccount.ended) {
      talker.info('${service.title}: the sign-in has ended');
      unawaited(marks.setAccount(TrackerMark.ended));
      _changed();
    }
    unawaited(_logged('the version it ended in', _noteVersion));
  }

  Future<void> _noteVersion() async {
    final at = _signIn;
    final version = await _appVersion();
    if (at == _signIn && account == TrackerAccount.ended) {
      await marks.setEndedIn(version);
    }
  }

  /// The round's part (Rulings 6E-R2 and 6E-R3): renews a sign-in that wasn't
  /// renewed for a week, by a clock that may have run wrong either way, or that
  /// nobody knows the last renewal of; and tries an ended one again, once after
  /// each update of the app, since a service also refuses for a wrong id in our
  /// build. Then it has the service asked whose a sign-in is that has no
  /// [owner], with the pair that was renewed if one was, and doesn't wait for
  /// that. It never throws a [TrackerFailure].
  Future<void> keepUp() async {
    await _renewInTime();
    if (account == TrackerAccount.connected && owner == null) _wantOwner();
  }

  Future<void> _renewInTime() async {
    if (_link.renew == null) return;
    try {
      switch (account) {
        case TrackerAccount.connected || TrackerAccount.stuck:
          final last = marks.renewed;
          if (last != null &&
              clock.now().difference(last).abs() < kTrackerRenewEvery) {
            return;
          }
          final at = _signIn;
          final pair = _pair ?? await _load();
          if (at == _signIn && _canRenew(pair)) await _renew(pair);
        case TrackerAccount.ended:
          if (marks.endedIn != await _appVersion()) await _tryAgain();
        case TrackerAccount.unknown || TrackerAccount.notConnected:
      }
    } on TrackerFailure {
      // The next round tries again, and an end is marked.
    }
  }

  Future<void> _tryAgain() async {
    final at = _signIn;
    final _Pair pair;
    try {
      pair = await _turns.take(_stored);
    } on Object {
      return;
    }
    if (at != _signIn || account != TrackerAccount.ended) return;
    if (_canRenew(pair)) {
      await _renew(pair);
    } else if (!pair.keptBack || await _neverRenewed(pair)) {
      await _noteVersion();
    }
  }

  // -- Whose it is -------------------------------------------------------------

  @override
  String? get owner => switch (account) {
    TrackerAccount.unknown || TrackerAccount.notConnected => null,
    TrackerAccount.connected ||
    TrackerAccount.stuck ||
    TrackerAccount.ended => _owner ?? marks.owner,
  };

  @override
  Future<void> learnOwner(
    Future<String> Function(TrackerAccess access) ask, {
    required Future<bool> Function(String owner) claim,
  }) {
    final running = _learning;
    if (running != null) return running;
    late final Future<void> learning;
    learning = _learnNow(ask, claim).whenComplete(() {
      if (identical(_learning, learning)) _learning = null;
    });
    return _learning = learning;
  }

  Future<void> _learnNow(
    Future<String> Function(TrackerAccess access) ask,
    Future<bool> Function(String owner) claim,
  ) async {
    final at = _signIn;
    final owner = await call((access) async {
      try {
        return await ask(access);
      } on TrackerRefused {
        // Where nothing renews it, a refusal ends the sign-in, and one of this
        // question alone must not: the sign-in may be good for all the rest. One
        // that is over shows with the next thing it is told.
        if (_pair case final pair? when !_canRenew(pair)) {
          throw const TrackerUnreadable();
        }
        rethrow;
      }
    });
    _expect(at);
    _owner = owner;
    final isClaimed = await claim(owner);
    if (isClaimed && at == _signIn) await marks.setOwner(owner);
  }

  /// Has the service asked for the [owner], beside whatever goes on here.
  void _wantOwner() => unawaited(_logged('the owner', _askOwner));

  // -- Signing in and out ------------------------------------------------------

  @override
  Future<void> connected(TrackerTokens tokens) async {
    _secrets.askAgain();
    final pair = _pairOf(tokens);
    // A second one, while the disk still takes the first one's.
    final replaces = _isReplacing;
    _nextSignIn(pair);
    // A sign-in there was, or one from v2 that nobody has looked for, is over
    // on the disk before the first name changes: killed halfway, the app must
    // not find one person's token beside another's.
    final over = switch (account) {
      TrackerAccount.connected ||
      TrackerAccount.unknown => marks.setAccount(TrackerMark.none),
      _ => null,
    };
    // And the owner, over an ended one too: what waits for that person would go
    // to this one.
    final cleared = marks.setOwner(null);
    // Nobody has signed out, so what waits to be sent stays.
    _isReplacing = replaces || over != null;
    final at = _signIn;
    _changed();
    try {
      await over;
      if (!await cleared) throw StateError('the last owner is still kept');
      await _keep(pair, at: clock.now());
    } on Object {
      if (identical(_pair, pair)) {
        _pair = null;
        _tellService(pair);
      }
      rethrow;
    } finally {
      if (at == _signIn && _isReplacing) {
        _isReplacing = false;
        // It couldn't be kept: nobody is signed in after all.
        if (account == TrackerAccount.notConnected) _changed();
      }
    }
    if (at == _signIn) LastRestore.noteSignIn(_link.accessName);
    // Beside it: whoever has signed in waits for nothing more.
    if (at == _signIn && account == TrackerAccount.connected) _wantOwner();
  }

  static _Pair _pairOf(TrackerTokens tokens) => _Pair(
    access: tokens.access,
    refresh: tokens.refresh,
    expiresAt: tokens.expiresAt,
  );

  @override
  void giveBack(TrackerTokens tokens) => _tellService(_pairOf(tokens));

  @override
  Future<void> signOut() async {
    _secrets.askAgain();
    final known = _pair;
    final unread = switch (account) {
      TrackerAccount.notConnected || TrackerAccount.ended => false,
      _ => known == null,
    };
    _nextSignIn(null);
    LastRestore.noteSignOut(_link.accessName);
    // On the disk before the first name goes: killed in between, the app must
    // find nobody signed in, and not a renewal token it could use.
    final marked = Future.wait([
      marks.setAccount(TrackerMark.left),
      marks.setRenewed(null),
      marks.setEndedIn(null),
      marks.setOwner(null),
    ]);
    _changed();
    if (known != null) _tellService(known);
    await Future.wait([
      _logged('what waits to be sent', _dropReports),
      _turns.take(() async {
        await marked;
        await _forgetNames(tell: unread);
      }),
    ]);
  }

  /// The next sign-in, with [pair], or nobody's without one. What is on its way
  /// for the last one lands nowhere from here on.
  void _nextSignIn(_Pair? pair) {
    _signIn++;
    _pair = pair;
    _stuck = false;
    _refused = null;
    _loading = null;
    _renewing = null;
    _owner = null;
    _learning = null;
    _isReplacing = false;
  }

  /// Deletes the service's names, each whatever became of the others. To
  /// [tell] the service, the token is read first.
  Future<void> _forgetNames({required bool tell}) async {
    if (tell && _link.revoke != null) {
      try {
        _tellService(await _stored());
      } on Object {
        // The store won't say: the service isn't told.
      }
    }
    for (final name in [
      _link.accessName,
      _link.refreshName,
      _link.expiryName,
    ]) {
      if (name != null) await _logged('a token', () => _secrets.delete(name));
    }
  }

  /// Lets the service forget [pair]. Nobody waits for it, and its failure is
  /// its client's to log.
  void _tellService(_Pair pair) {
    final revoke = _link.revoke;
    if (revoke == null || pair.access == null) return;
    Future.sync(() => revoke(_accessOf(pair))).ignore();
  }

  /// Runs [work] on [what], whose failure is logged by its type and goes no
  /// further.
  Future<void> _logged(String what, Future<void> Function() work) async {
    try {
      await work();
    } on Object catch (error) {
      talker.warning(
        '${service.title}: $what could not be kept or deleted '
        '(${error.runtimeType})',
      );
    }
  }

  /// Tells the listeners. One that throws is reported, and holds up neither the
  /// others nor what comes after: a sign-out has names to delete.
  void _changed() {
    for (final listener in [..._listeners]) {
      if (!_listeners.contains(listener)) continue;
      try {
        listener();
      } on Object catch (error, stack) {
        Zone.current.handleUncaughtError(error, stack);
      }
    }
  }
}

/// Work done one piece after another.
final class _Turns {
  /// The last piece in line, or null while there is none.
  Future<void>? _last;

  /// Runs [job] once every one before it is done, whatever became of it.
  Future<T> take<T>(Future<T> Function() job) async {
    final before = _last;
    final done = Completer<void>();
    final turn = _last = done.future;
    if (before != null) await before;
    try {
      return await job();
    } finally {
      if (identical(_last, turn)) _last = null;
      done.complete();
    }
  }
}
