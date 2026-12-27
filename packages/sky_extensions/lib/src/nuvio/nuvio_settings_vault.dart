/// The settings saved for Nuvio's scrapers, and the key that the passwords among
/// them are encrypted with (plan 6G, 6G-R1).
library;

import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionIds,
        NuvioSettings,
        NuvioSettingsRow,
        NuvioSettingsStore,
        SecureKeys,
        SecureStore,
        SecureStorePress;

import '../logging/extension_log.dart';
import '../runtime/extension_worker.dart';
import '../runtime/secret_texts.dart' show saysNothing;
import '../skystream/skystream_models.dart' show looksLikeSkyStreamSecret;
import 'nuvio_models.dart' show NuvioSettingsField;
import 'nuvio_sealed_row.dart';

/// Whether the passwords saved for a scraper can be read.
enum NuvioSettingsState {
  /// Each of them, or there is none.
  fine,

  /// Not now: the secure store doesn't say what the key is. It may again.
  unreadable,

  /// Not any more: the key is gone, as on a new phone set up from a backup, or
  /// it is another one, or a value lies where it doesn't belong. The password
  /// has to be entered again.
  missing,
}

/// What is saved for one scraper.
@immutable
final class NuvioSavedSettings {
  const NuvioSavedSettings({
    this.values = const {},
    this.passwords = const {},
    this.unread = const {},
    this.state = NuvioSettingsState.fine,
  });

  /// The settings, in the order they were saved in, but for those of [unread].
  final Map<String, Object?> values;

  /// The names of the settings that hold a password, those of [unread] too.
  final Set<String> passwords;

  /// The names of the settings whose password is there and can't be read. It
  /// can be empty though [state] isn't fine: of a row that isn't whole, nobody
  /// knows them.
  final Set<String> unread;

  final NuvioSettingsState state;

  /// How much there is, and nothing of it.
  @override
  String toString() =>
      'NuvioSavedSettings(${state.name}, ${values.length} values, '
      '${passwords.length} passwords, ${unread.length} unread)';
}

/// Nothing was saved: some scraper's password is encrypted, the secure store
/// doesn't say with what key, and a new one would make it unreadable for good.
final class NuvioKeyUnreadable implements Exception {
  const NuvioKeyUnreadable();

  @override
  String toString() => "The key of the saved passwords can't be read";
}

/// The one way to the settings saved for Nuvio's scrapers: a row for each, with
/// its passwords encrypted ([NuvioRow]) by one key that lies in the app's secure
/// store.
///
/// **Whose they are,** [NuvioSettingsStore] says at each read and each write
/// (6G-R18): a scraper has a row of its own, which goes with its repository, or
/// uses the one that v2 left, with others that were there then. Nothing here
/// remembers which.
///
/// **Which values are passwords:** those the scraper's form marks ([mark]), those
/// whose name looks like one, and those that were encrypted before. A wrong guess
/// costs little: a run gets the value as it was, but for a phone that has the
/// rows and not the key, where it is missing until the form is saved. What says nothing is
/// never one: an empty text, a yes or no.
///
/// **What v2 left in the clear** is encrypted by [moveAll], for every scraper,
/// and by [mark] when its form is read. Reading, encrypting and writing are one
/// step of the store's queue, so a save or a removal in between isn't undone, and
/// a kill leaves the old row or the new one.
///
/// **The key is asked for at the first need,** a run, a move or a save of a
/// password, never before, and kept in memory from then on. It is made
/// - as long as nothing is encrypted yet, whether the store says that there is
///   none or says nothing. The app's store keeps it in its plain copy then, no
///   worse than before;
/// - later by a save alone, when the store says that there is none. A move waits:
///   nobody asked for it, and the key may be back, as when somebody wouldn't
///   unlock the store;
/// - when the person has been told what it costs (`save`'s `anyway`).
///
/// It is read back before anything is encrypted with it. While it can't be had,
/// nothing is moved, nothing that is encrypted is written over, and a scraper that
/// needs it is [NuvioSettingsState.unreadable].
///
/// There is one of these for the app: it alone makes the key.
final class NuvioSettingsVault {
  /// A vault over the rows in [rows], its key in [secrets].
  ///
  /// - [keyMayHide] says that [secrets] can't see everything that is kept in it
  ///   in this launch, so that "none" is no answer
  ///   (`AppSecrets.copiesFailed`).
  /// - [newKeyRests] is how long a new key is left alone before it is read back,
  ///   for a store that answers before the key is on the disk.
  /// - [log] takes warnings, which name kinds of failures only.
  NuvioSettingsVault({
    required this._secrets,
    required this._rows,
    this._keyMayHide,
    this._newKeyRests = Duration.zero,
    this._log,
  });

  final SecureStore _secrets;
  final NuvioSettingsStore _rows;
  final bool Function()? _keyMayHide;
  final Duration _newKeyRests;
  final ExtensionLog? _log;

  /// The key, once it has been read or made. There is never a second one: while
  /// it is known, nothing asks for another.
  NuvioValueKey? _key;

  /// The questions for the key and its making, one after another, so that nobody
  /// reads while another one makes it, and no two make it.
  final _Line _keyLine = _Line();

  /// The saves, one after another: an older one that waits for the key must not
  /// overwrite a newer one that didn't have to.
  final _Line _saveLine = _Line();

  /// When the secure store last refused to say what the key is. An answer that
  /// only took too long is none: the next run asks again.
  DateTime? _refusedAt;

  /// How long that holds for a run: on Linux each question can open a window
  /// that asks for the key ring's password, and a title asks for every scraper.
  static const Duration _refusalHolds = Duration(minutes: 5);

  /// The names known to hold a password in a row: from it, where they were
  /// encrypted, and from the forms of those that use it. What a scraper's form
  /// says is under its own row too, whichever it uses: a save of that form goes
  /// by it, though the shared one has gone since.
  final Map<NuvioSettingsRow, Set<String>> _marked = {};

  void _mark(NuvioSettingsRow row, Set<String> names) {
    if (names.isNotEmpty) (_marked[row] ??= {}).addAll(names);
  }

  /// Those of [scraper], whose settings are in [row].
  Set<String> _marksOf(ExtensionId scraper, NuvioSettingsRow row) => {
    ...?_marked[_ownRowOf(scraper)],
    ...?_marked[row],
  };

  static NuvioSettingsRow _ownRowOf(ExtensionId scraper) {
    final (:slug, :scraperId) = ExtensionIds.nuvioParts(scraper);
    return NuvioSettingsRow.own(slug, scraperId);
  }

  // -- Reading ----------------------------------------------------------------

  /// What is saved for [scraper]. It never throws: a row that can't be read is
  /// [NuvioSettingsState.unreadable], and the log hears of it.
  ///
  /// The key is asked for only when something in the row is encrypted.
  ///
  /// With [anew], for a person's form, the store is asked for it even when it
  /// has just refused.
  Future<NuvioSavedSettings> open(
    ExtensionId scraper, {
    bool anew = false,
  }) async {
    try {
      var found = await _rows.read(scraper);
      while (true) {
        final saved = await _open(scraper, found, anew: anew);
        if (saved.state != NuvioSettingsState.missing) return saved;
        // A save may have written the row anew since, with a key made anew.
        final now = await _rows.read(scraper);
        if (now == found) return saved;
        found = now;
      }
    } on Object catch (error) {
      _warn('what is saved for a scraper could not be read', error);
      return const NuvioSavedSettings(state: NuvioSettingsState.unreadable);
    }
  }

  Future<NuvioSavedSettings> _open(
    ExtensionId scraper,
    NuvioSettings found, {
    required bool anew,
  }) async {
    final (:row, value: text) = found;
    if (text == null || text.isEmpty) return const NuvioSavedSettings();
    NuvioValueKey? key;
    var refused = false;
    final isSealed = text.startsWith(kNuvioSealedMark);
    if (isSealed) (:key, :refused) = await _askForKey(anew: anew);
    final most = isSealed ? _mostSealedHere : _mostPlainHere;
    final (:fault, :names, :values, :unread) = text.length > most
        ? await _openedAway(text, key, row)
        : _opened(text, key, row);
    _mark(row, names);
    final marked = _marksOf(scraper, row);
    return NuvioSavedSettings(
      values: values,
      passwords: {
        ...unread,
        for (final MapEntry(key: name, :value) in values.entries)
          if (_isPassword(name, value, marked)) name,
      },
      unread: unread,
      state: switch (fault) {
        NuvioRowFault.newer => NuvioSettingsState.unreadable,
        NuvioRowFault.damaged => NuvioSettingsState.missing,
        null when unread.isEmpty => NuvioSettingsState.fine,
        null when refused => NuvioSettingsState.unreadable,
        null => NuvioSettingsState.missing,
      },
    );
  }

  /// The texts to cut out of whatever a run of [scraper] with [values] says: its
  /// passwords, however short. Which row they came from it doesn't ask: a name
  /// that is one's in either counts.
  List<String> secretsIn(ExtensionId scraper, Map<String, Object?> values) {
    final (slug: _, :scraperId) = ExtensionIds.nuvioParts(scraper);
    final marked = _marksOf(scraper, NuvioSettingsRow.shared(scraperId));
    return {
      for (final MapEntry(key: name, :value) in values.entries)
        if (_isPassword(name, value, marked)) ..._textsOf(value),
    }.toList();
  }

  // -- Writing ----------------------------------------------------------------

  /// Saves [values] for [scraper], as one write of the row it uses then, which it
  /// gives. A save that leaves nothing in it deletes it.
  ///
  /// A password that is saved and that [values] doesn't name stays as it lies,
  /// read or not, encrypted or not yet, unless [remove] names it: a form that
  /// can't show it needn't know it. One that can't be read any more goes when
  /// [form] doesn't have it either, the names on the form that is saved: nobody
  /// could enter it again, and the scraper would never run. Everything else that
  /// [values] doesn't name goes. When the scraper's repository is removed before
  /// the save has its turn, nothing is saved, and it gives null.
  ///
  /// It throws [NuvioKeyUnreadable], and writes nothing, when [values] hold a
  /// password and the key can't be had though something is encrypted with it.
  /// With [anyway] a new key is made then, and every other password that was
  /// encrypted is [NuvioSettingsState.missing] from then on. It throws as
  /// `jsonEncode` does for values that are no JSON, and as the stores do.
  Future<NuvioSettingsRow?> save(
    ExtensionId scraper,
    Map<String, Object?> values, {
    Set<String> remove = const {},
    Set<String>? form,
    bool anyway = false,
  }) async {
    final given = jsonEncode(values);
    final since = _rows.changesOf(scraper);
    NuvioSettingsRow? savedIn;
    var leavesClear = false;
    await _saveLine.run(() async {
      var key = _key;
      bool? isLost;
      while (true) {
        _Stop? stop;
        savedIn = await _rows.change(scraper, since: since, (row, old) async {
          final save = (
            given: given,
            remove: remove,
            form: form,
            marked: _marksOf(scraper, row),
            isLost: isLost,
          );
          final saved = given.length + (old?.length ?? 0) > _mostSealedHere
              ? await _savedAway(old, save, key, row)
              : _saved(old, save, key, row);
          leavesClear = saved.leavesClear;
          stop = saved.stop == _Stop.newer && anyway ? null : saved.stop;
          return stop == null ? saved.text : old;
        });
        switch (stop) {
          case null:
            return;
          case _Stop.newer:
            throw const NuvioKeyUnreadable();
          case _Stop.answer:
            final answer = await _askForKey(anew: true);
            key = answer.key;
            isLost = key == null && !answer.refused;
          case _Stop.key:
            key = await _keyToSeal(
              isSave: true,
              anyway: anyway,
              asked: isLost != null,
            );
        }
      }
    });
    final row = savedIn;
    // It was there before, so the person needn't wait for a key.
    if (row != null && leavesClear) unawaited(_encrypt(row));
    return row;
  }

  /// Takes up which of [fields], [scraper]'s form, hold a password, and encrypts
  /// what of its passwords still lies in the clear, one that only its name tells
  /// too. It never throws.
  Future<void> mark(
    ExtensionId scraper,
    Iterable<NuvioSettingsField> fields,
  ) async {
    final names = {
      for (final field in fields)
        if (field.key.isNotEmpty && _isMarked(field)) field.key,
    };
    _mark(_ownRowOf(scraper), names);
    try {
      final (:row, value: _) = await _rows.read(scraper);
      _mark(row, names);
      await _encrypt(row);
    } on Object catch (error) {
      _warnOfClear(error);
    }
  }

  /// Whether [field] is a password's: the form says so, or what it is called
  /// does and it is typed in, for then the form hides it too.
  static bool _isMarked(NuvioSettingsField field) =>
      field.isPassword ||
      (field.type == 'text' || field.type == 'number') &&
          looksLikeSkyStreamSecret(field.label);

  /// Whether [value], what is saved for [field], is a password: what a save keeps
  /// that doesn't name it, once [mark] has had the field.
  ///
  /// It is the rule by which a form leaves a value out. By any other one, a value
  /// that the form hides and that this doesn't keep would be gone with the next
  /// save.
  static bool isPassword(NuvioSettingsField field, Object? value) =>
      _isPassword(field.key, value, _isMarked(field) ? {field.key} : null);

  /// Encrypts what of the passwords in [row] lies in the clear. It never throws.
  Future<void> _encrypt(NuvioSettingsRow row) async {
    try {
      final (:hasMoved, :why) = await _move(row);
      if (hasMoved) await _rows.dropReplaced();
      if (why != null) _warnOfNoKey(why);
    } on Object catch (error) {
      _warnOfClear(error);
    }
  }

  /// Encrypts every password that lies in the clear and can be told by its name,
  /// one row after another, until [stop] says so. It never throws, and a
  /// second one at the same time, or later, finds nothing left to do.
  ///
  /// It ends where the key can't be had. A row that can't be written is passed
  /// over. Either way the next one goes on.
  ///
  /// The texts it replaced are taken out of the database at its end, and those
  /// that a save replaced since, or a pass that was killed, as far as
  /// [NuvioSettingsStore.dropReplaced] says.
  Future<void> moveAll({bool Function()? stop}) async {
    Object? failure;
    var hasRows = false;
    try {
      for (final row in await _rows.rows()) {
        hasRows = true;
        if (stop?.call() ?? false) break;
        try {
          final (hasMoved: _, :why) = await _move(row);
          if (why != null) {
            _warnOfNoKey(why);
            break;
          }
        } on Object catch (error) {
          failure = error;
        }
      }
      if (hasRows) await _rows.dropReplaced();
    } on Object catch (error) {
      failure = error;
    }
    if (failure != null) _warn('passwords were left as they were', failure);
  }

  /// Encrypts what [row]'s row holds in the clear and shouldn't, and gives
  /// whether it did, or why the key for it can't be had. It throws as the rows' store does.
  Future<({bool hasMoved, Object? why})> _move(NuvioSettingsRow row) async {
    var key = _key;
    while (true) {
      var needsKey = false;
      var hasMoved = false;
      // Nothing is done where nothing is saved, or it was removed meanwhile.
      await _rows.rewrite(row, (old) async {
        final marked = {...?_marked[row]};
        final moved = old.length > _mostSealedHere
            ? await _movedAway(old, marked, key, row)
            : _moved(old, marked, key, row);
        needsKey = moved == null;
        hasMoved = moved != null && moved != old;
        return moved ?? old;
      });
      if (!needsKey) return (hasMoved: hasMoved, why: null);
      try {
        key = await _keyToSeal(isSave: false);
      } on Object catch (error) {
        return (hasMoved: false, why: error);
      }
    }
  }

  // -- Whose they are -----------------------------------------------------------

  /// [NuvioSettingsStore.openShares].
  Future<List<String>> openShares() => _rows.openShares();

  /// [NuvioSettingsStore.settle].
  Future<void> settle(Map<String, Iterable<String>> lists) =>
      _rows.settle(lists);

  /// Removes the rows that v2 left and that nobody shares any more, once that can
  /// be said ([NuvioSettingsStore.dropUnshared]), and takes what was in them out of
  /// the database, with what went with the repository at [removed]
  /// ([NuvioSettingsStore.dropReplaced]). The key stays.
  Future<void> dropUnshared({String? removed}) async {
    if (removed != null) {
      final slug = ExtensionIds.nuvioSlug(removed);
      _marked.removeWhere((row, _) => row.slug == slug);
    }
    final gone = await _rows.dropUnshared();
    gone.forEach(_marked.remove);
    if (gone.isNotEmpty || removed != null) await _rows.dropReplaced();
  }

  // -- The key ----------------------------------------------------------------

  /// The key, or null when there is none, and whether that is no answer: the
  /// store said nothing, or it may hold another key that it can't see. But for a
  /// person who waits ([anew]), a refusal of a moment ago is an answer too.
  Future<_KeyAnswer> _askForKey({required bool anew}) async =>
      _key == null ? await _keyLine.run(() => _ask(anew: anew)) : _known;

  _KeyAnswer get _known => (key: _key, refused: _keyMayHide?.call() ?? false);

  Future<_KeyAnswer> _ask({required bool anew}) async {
    if (_key != null) return _known;
    if (_refusedAt case final at?
        when !anew && clock.now().difference(at).abs() < _refusalHolds) {
      return (key: null, refused: true);
    }
    if (anew) _secrets.askAgain();
    final String? text;
    try {
      text = await _secrets.read(SecureKeys.extensionValuesKey);
    } on TimeoutException {
      return (key: null, refused: true); // Slow today, whole by the next run.
    } on Object {
      _refusedAt = clock.now();
      return (key: null, refused: true); // The store tells the log itself.
    }
    _refusedAt = null;
    if (text == null) return _known;
    _key = NuvioValueKey.parse(text);
    // A text that is no key may be one to a later version of the app.
    return _key == null ? (key: null, refused: true) : _known;
  }

  /// The key to encrypt with, made when there is none. It throws
  /// [NuvioKeyUnreadable] when something is encrypted with one that can't be had,
  /// but for a save ([isSave]) once the store says that there is none, or with
  /// [anyway]; and as the store does when that doesn't keep the new one.
  ///
  /// A save that has [asked] for the key before goes by that answer: one press
  /// asks the person once.
  Future<NuvioValueKey> _keyToSeal({
    required bool isSave,
    bool anyway = false,
    bool asked = false,
  }) => _keyLine.run(() async {
    final (:key, :refused) = await _ask(anew: isSave && !asked);
    if (key != null) return key;
    final canWait = !isSave || (refused && !anyway);
    if (canWait && await _isAnySealed()) throw const NuvioKeyUnreadable();
    final made = NuvioValueKey.make();
    await _secrets.write(SecureKeys.extensionValuesKey, made.stored);
    if (_newKeyRests > Duration.zero) {
      await Future<void>.delayed(_newKeyRests);
    }
    final kept = await _secrets.read(SecureKeys.extensionValuesKey);
    if (kept != made.stored) throw StateError('the new key was not kept');
    return _key = made;
  });

  Future<bool> _isAnySealed() async =>
      (await _rows.rows(startingWith: kNuvioSealedMark)).isNotEmpty;

  void _warnOfNoKey(Object why) =>
      _warn('passwords were left as they were, for want of their key', why);

  void _warnOfClear(Object why) =>
      _warn("a scraper's passwords were left as they were", why);

  void _warn(String what, Object error) {
    try {
      _log?.call('Nuvio settings: $what (${error.runtimeType})', warning: true);
    } on Object {
      // A log that throws does no harm.
    }
  }
}

typedef _KeyAnswer = ({NuvioValueKey? key, bool refused});

/// Runs one action after another, in the order they came.
final class _Line {
  Future<void> _last = Future<void>.value();

  Future<T> run<T>(Future<T> Function() action) {
    final before = _last;
    final ended = Completer<void>();
    _last = ended.future;
    return before.then((_) => action()).whenComplete(ended.complete);
  }
}

// -- The work on a row's text ---------------------------------------------------
//
// Functions of their own, so that each can run in a worker too: a closure made in
// a method can share its context with others there, and then can't be sent.

/// The longest row with an encrypted value, or with one to encrypt, that is
/// worked on here, in characters: the cipher takes up to 7 µs a byte on a weak
/// device, and a millisecond a value.
const int _mostSealedHere = 1024;

/// The longest row with none that is read here.
const int _mostPlainHere = 16 * 1024;

const String _workerName = 'nuvio settings';

/// How many rows a worker has worked on, for a test.
@visibleForTesting
int debugNuvioRowsAway = 0;

typedef _Opened = ({
  NuvioRowFault? fault,
  Set<String> names,
  Map<String, Object?> values,
  Set<String> unread,
});

/// What [text], which [at] has, holds, with what [key] opens.
_Opened _opened(String text, NuvioValueKey? key, NuvioSettingsRow at) {
  final row = NuvioRow.parse(text);
  final (:values, :unread) = row.opened(
    key,
    slug: at.slug,
    scraperId: at.scraperId,
  );
  return (fault: row.fault, names: row.sealed, values: values, unread: unread);
}

Future<_Opened> _openedAway(
  String text,
  NuvioValueKey? key,
  NuvioSettingsRow at,
) {
  debugNuvioRowsAway++;
  return runExtensionWorker(
    () => _opened(text, key, at),
    debugName: _workerName,
  );
}

/// [old], which [at] has, with every password encrypted: itself when they are, or
/// when it can't be read or written, and null when that takes a key and [key] is
/// none.
String? _moved(
  String old,
  Set<String> marked,
  NuvioValueKey? key,
  NuvioSettingsRow at,
) {
  final row = NuvioRow.parse(old);
  final open = _inTheClear(row, marked);
  if (open.isEmpty) return old;
  if (key == null) return null;
  try {
    return _sealed(row, open, key, at).text;
  } on JsonUnsupportedObjectError {
    return old; // A number too large for a run to get, either.
  }
}

Future<String?> _movedAway(
  String old,
  Set<String> marked,
  NuvioValueKey? key,
  NuvioSettingsRow at,
) {
  debugNuvioRowsAway++;
  return runExtensionWorker(
    () => _moved(old, marked, key, at),
    debugName: _workerName,
  );
}

/// Why a row wasn't made.
enum _Stop {
  /// It takes a key.
  key,

  /// It takes the store's word on whether what is encrypted can be read.
  answer,

  /// A later version of the app wrote the one that stands.
  newer,
}

/// What a save was given, as `NuvioSettingsVault.save` has it: the settings as a
/// JSON object, the names to remove, those on the form and those known to hold a
/// password; and whether nothing encrypted can be read any more, null when nobody
/// has asked.
typedef _Save = ({
  String given,
  Set<String> remove,
  Set<String>? form,
  Set<String> marked,
  bool? isLost,
});

/// The row a save makes, null when nothing is left in it; why it made none; and
/// whether it leaves a password in the clear that lay so before. With
/// [_Stop.newer], the row is what it would be without the one that stands.
typedef _SavedRow = ({String? text, _Stop? stop, bool leavesClear});

_SavedRow _saved(
  String? old,
  _Save save,
  NuvioValueKey? key,
  NuvioSettingsRow at,
) {
  final before = NuvioRow.parse(old);
  final values = NuvioRow.parse(save.given);
  final marked = {...save.marked, ...before.sealed};
  final named = {...values.fields.keys, ...save.remove};
  final unshown = switch (save.form) {
    null => const <String>{},
    final form => before.sealed.difference({...named, ...form}),
  };
  if (unshown.isNotEmpty && key == null && save.isLost == null) {
    return (text: null, stop: _Stop.answer, leavesClear: false);
  }
  final lost = switch (key) {
    _ when unshown.isEmpty => const <String>{},
    null => save.isLost! ? unshown : const <String>{},
    final key => unshown.intersection(
      before.opened(key, slug: at.slug, scraperId: at.scraperId).unread,
    ),
  };
  final kept = {
    ...before.sealed,
    ..._inTheClear(before, marked),
  }.difference({...named, ...lost});
  final row = values.keeping(kept, before: before);
  final open = _inTheClear(row, marked);
  if (key == null && open.any(values.fields.containsKey)) {
    return (text: null, stop: _Stop.key, leavesClear: false);
  }
  return (
    text: row.fields.isEmpty
        ? null
        : (key == null ? row : _sealed(row, open, key, at)).text,
    stop: before.fault == NuvioRowFault.newer ? _Stop.newer : null,
    leavesClear: key == null && open.isNotEmpty,
  );
}

Future<_SavedRow> _savedAway(
  String? old,
  _Save save,
  NuvioValueKey? key,
  NuvioSettingsRow at,
) {
  debugNuvioRowsAway++;
  return runExtensionWorker(
    () => _saved(old, save, key, at),
    debugName: _workerName,
  );
}

/// [row], which [at] is to have, with the settings [open] encrypted.
NuvioRow _sealed(
  NuvioRow row,
  List<String> open,
  NuvioValueKey key,
  NuvioSettingsRow at,
) => row.sealing(open, key, slug: at.slug, scraperId: at.scraperId);

/// The names of [row]'s settings that hold a password and aren't encrypted.
List<String> _inTheClear(NuvioRow row, Set<String> marked) => [
  for (final MapEntry(key: name, :value) in row.fields.entries)
    if (!row.sealed.contains(name) && _isPassword(name, value, marked)) name,
];

/// Whether [value] is a password, by the setting's [name], which is known to be
/// one's when it is among [marked].
bool _isPassword(String name, Object? value, Set<String>? marked) {
  final isMarked = marked?.contains(name) ?? false;
  if (!isMarked && !looksLikeSkyStreamSecret(name)) return false;
  return _textsOf(value).any((text) => isMarked || !saysNothing(text));
}

/// The texts of [value], any JSON value: itself, or what a list or an object
/// holds. A number is one, a yes or no and an empty text are none.
Iterable<String> _textsOf(Object? value) sync* {
  final pending = [value];
  while (pending.isNotEmpty) {
    switch (pending.removeLast()) {
      case final String text when text.trim().isNotEmpty:
        yield text;
      case final num number:
        yield '$number';
      case final List<Object?> list:
        pending.addAll(list);
      case final Map<String, Object?> map:
        pending.addAll(map.values);
      default:
        break;
    }
  }
}
