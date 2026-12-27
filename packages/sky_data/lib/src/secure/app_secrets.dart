import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:sky_core/sky_core.dart' show LogLevel;

import 'key_ring_store.dart';
import 'patiently.dart';
import 'secret_copies.dart';
import 'secure_store.dart';

/// The app's secrets, those of [SecureKeys.isOne]: in the platform's secure
/// store, and what that store refuses in a plain copy (plan 6E, ruling
/// 6E-R5).
///
/// A store can refuse every call, for as long as the app is installed: the
/// protected keychain of a Mac refuses a build without its entitlement, and a
/// Linux may have no secret service, or a key ring its owner leaves locked.
/// Without a second place, such a person is signed out at every start. v2 had
/// one, its settings, and this class keeps it.
///
/// **The store comes first, always.** What it refuses, for whatever reason,
/// goes into a plain copy ([SecretCopies]), under the secret's own
/// name, where v2's wrapper and the v2 importer put theirs. The empty text is
/// a deletion that the store still owes. Whoever has a store that works never
/// gets a copy, and nothing is written there.
///
/// **A copy is newer than the store's value,** since there is one only
/// because the store refused it. So it is what a read answers with, it changes
/// before the store does, and it goes only once the store has taken it. An app
/// killed between any two of these steps leaves the newer value, or the older
/// one while the call hadn't ended.
///
/// **A copy moves into the store** as soon as that takes it: with the next
/// write or deletion of its name, with [settle], and with the first read in a
/// launch that finds a copy, which settles them all without waiting for it.
///
/// **No answer within [patience] is a refusal,** and time in which the app
/// itself stood still doesn't count. The call is still out then and may land at
/// any time, on top of a newer value too, so the store isn't asked for that name
/// again until it is back: writes go into the copy, and a read without a copy
/// fails at once. When it is back, well or not, the copy moves in.
///
/// **Calls for one name run one after the other.** Another name's don't wait
/// for them.
///
/// **What fails.** A read that the store refuses fails with the store's own
/// error, so that a caller can tell a secret that isn't there from a store
/// that won't say. A write or a deletion fails only when the copy can't
/// be made either, since nothing keeps it then. One of
/// [SecureKeys.copiedOnlyShutOut] gets its copy only from an Apple keychain that
/// shuts the app out ([isShutOut]). Its write fails with every other refusal.
///
/// **The log** hears of a refusal once a launch, by the call and the kind of
/// failure. It never holds a value, and no name either, which would tell what
/// services somebody uses.
final class AppSecrets implements SecureStore {
  /// The secrets in `store`, with the plain copies in `copies`.
  ///
  /// Make one for a store and share it: the order of the calls is this
  /// object's to keep.
  AppSecrets({required this._store, required this._copies, this._log});

  /// How long the store has to answer a call.
  static const Duration patience = secretsPatience;

  final SecureStore _store;
  final SecretCopies _copies;
  final void Function(LogLevel level, String message)? _log;

  late final Map<String, _Secret> _secrets = {
    for (final name in SecureKeys.all) name: _Secret(name, this),
  };

  /// Whether a read has offered the store the copies in this launch.
  bool _offered = false;

  /// The lines the log has had in this launch.
  final Set<String> _said = {};

  /// Whether a sign-in, a password or another secret lies in a plain copy, for want
  /// of a store that takes it. It says nothing of [SecureKeys.copiedOnlyShutOut],
  /// for which [isInTheOpen] is there.
  ///
  /// Where the copies have a file of their own it says no until the first call
  /// for a secret has opened that. [listen] tells of that change too.
  bool get unprotected => _secrets.values.any(
    (secret) =>
        !SecureKeys.copiedOnlyShutOut.contains(secret._name) &&
        secret._isInTheOpen,
  );

  /// Whether the secret [key] lies in a plain copy. [listen] tells of it for
  /// [SecureKeys.copiedOnlyShutOut].
  bool isInTheOpen(String key) => _secretOf(key)._isInTheOpen;

  /// Whether the plain copies can't be reached in this launch. A read that finds
  /// nothing doesn't mean then that there is nothing: a copy may lie there, for
  /// the next launch to find. False until the first call for a secret.
  bool get copiesFailed => _copies.failure != null;

  /// Whether the store still owes a deletion ([SecretCopies.owesDeletion]).
  bool get owesDeletion => _copies.owesDeletion;

  /// Calls [changed] after each change of [unprotected], and of [isInTheOpen] for
  /// one of [SecureKeys.copiedOnlyShutOut], until the function it gives back is
  /// called.
  void Function() listen(void Function() changed) {
    // A closure of its own, so that one function can listen twice.
    void listener() => changed();
    if (_listeners.isEmpty) _told = _inTheOpen;
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  final Set<void Function()> _listeners = {};

  /// What the listeners know.
  (bool, bool) _told = (false, false);

  (bool, bool) get _inTheOpen =>
      (unprotected, SecureKeys.copiedOnlyShutOut.any(isInTheOpen));

  void _tellOfChange() {
    if (_listeners.isEmpty) return;
    final now = _inTheOpen;
    if (now == _told) return;
    _told = now;
    for (final listener in [..._listeners]) {
      // One before it may have ended it.
      if (!_listeners.contains(listener)) continue;
      try {
        listener();
      } on Object catch (error) {
        // The copy is made, or gone: what a listener does with it changes
        // nothing for whoever wrote the secret.
        _warn('a listener failed', error);
      }
    }
  }

  /// Makes [text] the plain copy of [name], or takes the copy away for null.
  Future<void> _putCopy(String name, String? text) async {
    try {
      await _copies.put(name, text);
    } finally {
      _tellOfChange();
    }
  }

  /// Offers the store the plain copies, one name after another, and ends at
  /// the first refusal. Without a copy, the store isn't asked.
  Future<void> settle() async {
    if (_openCopies() case final opening?) await opening;
    for (final secret in [..._secrets.values]) {
      if (!await secret.settle()) return;
    }
  }

  /// See [SecureStorePress.askAgain].
  void _askAgain() {
    if (_store case final KeyRingStore ring when ring.askAgain()) {
      unawaited(settle());
    }
  }

  @override
  Future<String?> read(String key) async => _secretOf(key).read();

  @override
  Future<void> write(String key, String value) async =>
      _secretOf(key).change(value, _Call.write, () => _store.write(key, value));

  @override
  Future<void> delete(String key) async =>
      _secretOf(key).change('', _Call.delete, () => _store.delete(key));

  /// Whether a plain copy answers a read of [key], with a secret or with a
  /// deletion that the store still owes: the store isn't asked then.
  Future<bool> copied(String key) async {
    final secret = _secretOf(key);
    if (_openCopies() case final opening?) await opening;
    return secret.copy != null;
  }

  _Secret _secretOf(String name) {
    if (!SecureKeys.isOne(name)) {
      throw ArgumentError('The name is none of SecureKeys');
    }
    return _secrets[name] ??= _Secret(name, this);
  }

  /// Has the copies settled, on the first call in a launch. Nobody waits.
  void _offerCopies() {
    if (_offered) return;
    _offered = true;
    unawaited(settle());
  }

  /// What a call waits for before it looks for a copy, or null when nothing
  /// holds it up.
  Future<void>? _openCopies() {
    final opening = _copies.open();
    if (opening == null) {
      _copiesOpened();
      return null;
    }
    return opening.then((_) {
      _copiesOpened();
      _tellOfChange();
    });
  }

  void _copiesOpened() {
    final failure = _copies.failure;
    if (failure != null) _warn('the plain copies did not open', failure);
    if (_knowsCopies) return;
    _knowsCopies = true;
    // Those of the profiles, one that was deleted among them, whose deletion
    // here the store may still owe.
    _copies.names.forEach(_secretOf);
  }

  /// Whether each copy that was there at the start has its [_Secret].
  bool _knowsCopies = false;

  void _refused(_Call call, Object error) =>
      _warn('a ${call.name} was refused', error);

  void _warn(String what, Object error) {
    final kind = [
      error.runtimeType,
      // The plugins' codes are fixed texts, and Apple's detail is a number.
      // A message, or a detail that is a text, may quote what was asked.
      if (error is PlatformException) ...[
        error.code,
        if (error.details is int) error.details,
      ],
    ].join(', ');
    final line = 'Secure store: $what ($kind)';
    if (_said.add(line)) _log?.call(LogLevel.warning, line);
  }
}

/// What a person's press means for the store.
extension SecureStorePress on SecureStore {
  /// The person has just pressed something that needs the store. A key ring that
  /// they left locked is asked for its password once more ([KeyRingStore]), at the
  /// next call, and offered what lies in plain copies because of that. Every other
  /// store is asked at each call anyway, and nothing happens.
  ///
  /// What the app does by itself never calls this: somebody who has said no would
  /// be asked again and again.
  void askAgain() {
    if (this case final AppSecrets secrets) secrets._askAgain();
  }

  /// Calls [opened] when a key ring that was left locked answers again
  /// ([KeyRingStore.whenOpened]), until the function it gives back is called. Every
  /// other store never says so.
  void Function() whenOpened(void Function() opened) => switch (this) {
    AppSecrets(_store: final KeyRingStore ring) => ring.whenOpened(opened),
    _ => () {},
  };
}

/// What the store can be asked.
enum _Call { read, write, delete }

/// One secret: its plain copy, and the calls for it.
///
/// A call takes its turn ([_inTurn]). The turn waits for the store's answer
/// where there is no copy to go by. Where there is one, the store is asked to
/// take it with nobody's turn held up ([_move]), so reads and writes go on
/// with the copy meanwhile.
final class _Secret {
  _Secret(this._name, this._app);

  final String _name;
  final AppSecrets _app;

  /// The last turn that was taken, or null when nobody has one.
  Future<void>? _turn;

  /// The call to the store that no turn waits for: a [_move], or one that was
  /// silent for too long. It completes when the call is back and the copy has
  /// been seen to: whether there is a point in looking again, which there
  /// isn't once the store has refused the copy as it stands.
  Future<bool>? _out;

  /// Whether [_out] has had its [AppSecrets.patience].
  bool _silent = false;

  /// The plain copy, or null when there is none. It is empty for a deletion.
  String? get copy => _app._copies[_name];

  bool get _isInTheOpen => copy?.isNotEmpty ?? false;

  Future<String?> read() => _inTurn(() async {
    final text = copy;
    if (text != null) {
      _app._offerCopies();
      return text.isEmpty ? null : text;
    }
    if (_out != null) {
      throw TimeoutException('The secure store has not answered yet');
    }
    try {
      return await _ask(_Call.read, () => _app._store.read(_name));
    } on Object catch (error) {
      _app._refused(_Call.read, error);
      rethrow;
    }
  });

  /// Makes [text] the secret, or deletes it when [text] is empty; [ask] has the
  /// store do it.
  Future<void> change(
    String text,
    _Call call,
    Future<void> Function() ask,
  ) async {
    final isGuarded =
        text.isNotEmpty && SecureKeys.copiedOnlyShutOut.contains(_name);
    final copied = await _inTurn(() async {
      // One that lies in the open has been shut out: the next takes its place there
      // first, as every copy does. An app that was signed anew since has it moved
      // into the store as soon as that takes it.
      if (isGuarded && !_isInTheOpen) {
        await _writeGuarded(text, call, ask);
        return false;
      }
      if (copy == null && _out == null) {
        var taken = true;
        try {
          await _ask(call, ask, text: text);
        } on Object catch (error) {
          _app._refused(call, error);
          taken = false;
        }
        await (taken
            ? _app._copies.overtaken(_name)
            : _app._putCopy(_name, text));
        return false;
      }
      await _app._putCopy(_name, text);
      return true;
    });
    if (copied) await settle();
  }

  Future<void> _writeGuarded(
    String text,
    _Call call,
    Future<void> Function() ask,
  ) async {
    if (_out != null) {
      throw TimeoutException('The secure store has not answered yet');
    }
    try {
      await _ask(call, ask, text: text);
    } on Object catch (error) {
      _app._refused(call, error);
      if (!isShutOut(error)) rethrow;
      return _app._putCopy(_name, text);
    }
    await _app._copies.overtaken(_name);
    // The deletion that was owed is over.
    if (copy != null) await _app._putCopy(_name, null);
  }

  /// Has the store take the copy. False once it has refused it, or has been
  /// silent for too long; true when there is no copy left.
  Future<bool> settle() async {
    while (copy != null) {
      if (_silent) return false;
      Future<bool>? moving;
      await _inTurn(() async {
        if (copy != null) moving = _out ?? _move();
      });
      final goOn = await switch (moving) {
        null => null,
        final out => patiently<bool>(out, () {
          // The store has answered, and only the copy's place is still at it.
          if (!identical(_out, out)) return out;
          _app._refused(_callFor(copy), TimeoutException(null));
          _silent = true;
          return false;
        }),
      };
      if (goOn == false) return false;
    }
    return true;
  }

  /// Runs [action] once every action before it has ended, and the copies are
  /// open, or won't be.
  Future<T> _inTurn<T>(Future<T> Function() action) async {
    final before = _turn;
    final ended = Completer<void>();
    final turn = _turn = ended.future;
    if (before != null) await before;
    try {
      if (_app._openCopies() case final opening?) await opening;
      return await action();
    } finally {
      if (identical(_turn, turn)) _turn = null;
      ended.complete();
    }
  }

  /// The store's answer. A call without one after [AppSecrets.patience] fails,
  /// and is left out.
  Future<T> _ask<T>(_Call call, Future<T> Function() ask, {String? text}) {
    final answer = Future.sync(ask);
    return patiently(answer, () {
      _silent = true;
      _leaveOut(call, answer, text: text);
      throw TimeoutException('The secure store has not answered');
    });
  }

  /// Asks the store to take the copy.
  Future<bool> _move() {
    final text = copy!;
    final store = _app._store;
    return _leaveOut(
      _callFor(text),
      Future.sync(
        () => text.isEmpty ? store.delete(_name) : store.write(_name, text),
      ),
      text: text,
      moves: true,
    );
  }

  static _Call _callFor(String? text) =>
      text?.isEmpty ?? true ? _Call.delete : _Call.write;

  /// Lets [answer] come whenever it does, and then has the copy move in, if
  /// there still is a point.
  ///
  /// [text] is what the store was asked to hold, empty for a deletion and null
  /// for a read. When it did so, and the copy says the same, the copy goes
  /// without another call: a store that is late every time would never see the
  /// end of it. When it refused to, and was asked for the copy's sake
  /// ([moves]), it isn't asked again: it would refuse for ever.
  Future<bool> _leaveOut(
    _Call call,
    Future<void> answer, {
    required String? text,
    bool moves = false,
  }) => _out = answer
      .then((_) => true)
      .catchError((Object error) {
        _app._refused(call, error);
        return false;
      })
      .then(
        (done) => _inTurn(() async {
          _out = null;
          _silent = false;
          final now = copy;
          if (now == null) {
            if (done && text != null) await _noteLate();
            return true;
          }
          if (now == text) {
            if (done) return _drop(now);
            if (moves) return false;
          }
          unawaited(_move());
          return true;
        }),
      );

  /// Notes a change that the store has made after its call was given up, for a
  /// launch whose copies did not open. Nobody waits for it any more, so one that
  /// fails is only logged.
  Future<void> _noteLate() async {
    try {
      await _app._copies.overtaken(_name);
    } on Object catch (error) {
      _app._warn('a late change could not be noted', error);
    }
  }

  /// Removes the copy, whose [text] the store holds now. The turn waits for it,
  /// so no newer value goes to the store while an older copy may still be on
  /// the disk.
  Future<bool> _drop(String text) async {
    try {
      await _app._putCopy(_name, null);
      return true;
    } on Object catch (error) {
      // The copies may no longer show it, but the next launch would find it on
      // the disk, and take it for newer than whatever the store holds by then.
      // Shown again, it is changed first, as any copy is.
      _app._putCopy(_name, text).ignore();
      _app._warn('a plain copy could not be removed', error);
      return false;
    }
  }
}
