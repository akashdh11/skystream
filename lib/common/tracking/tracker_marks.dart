import 'package:sky_data/sky_data.dart' show TrackerSyncStore;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The word the app's database keeps of a sign-in (Ruling 6E-R2).
enum TrackerMark {
  /// Somebody is signed in.
  connected,

  /// The sign-in is over, and nobody has been told yet.
  ended,

  /// The sign-in is over, and the message about it was shown.
  told,

  /// Nobody is signed in, as far as the app has found.
  none,

  /// Somebody has signed out. To everybody it is the same as [none], but for the
  /// import from version 2: one that is tried again brings a sign-in back where
  /// nobody was found, and never where somebody has ended it.
  left,
}

/// What the app's database keeps of one service's sign-in, beside the secrets
/// and without one: [account], [renewed], [endedIn] and [owner].
///
/// A mark reads as it was written last, from the moment of the write: a sign-out
/// is one for everybody at once, however long the disk takes. A write that fails
/// is logged by its type and holds for this launch alone.
final class TrackerMarks {
  /// The marks of [_service]'s sign-in in [_store].
  TrackerMarks(this._store, this._service);

  static const _accountKey = 'account';
  static const _renewedKey = 'renewed';
  static const _endedInKey = 'ended-in';
  static const _ownerKey = 'owner';

  final TrackerSyncStore _store;
  final SignInService _service;

  /// What was written through this object, by key: the store's own view follows
  /// once a write is on the disk.
  final Map<String, String?> _written = {};

  /// The last write of each key, which says whether the disk has it, and the keys
  /// whose write the disk refused.
  final Map<String, Future<bool>> _writes = {};
  final Set<String> _refused = {};

  /// Whether the marks can be read: the data layer is ready.
  bool get readable => _store.isWarm;

  /// Whether a missing mark can hide a sign-in from v2, which knew the trackers
  /// alone.
  bool get mayComeFromV2 => _service is Tracker && _store.secretsImported;

  /// How the sign-in stands, or null without a mark.
  TrackerMark? get account =>
      TrackerMark.values.asNameMap()[_read(_accountKey)];

  /// When the last renewal came, or null when none did.
  DateTime? get renewed {
    final ms = int.tryParse(_read(_renewedKey) ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// The app's version the sign-in ended in, or was last tried again in.
  String? get endedIn => _read(_endedInKey);

  /// The id of the account it is a sign-in of, or null while nobody knows it.
  String? get owner => _read(_ownerKey);

  Future<void> setAccount(TrackerMark mark) => _write(_accountKey, mark.name);

  Future<void> setRenewed(DateTime? at) =>
      _write(_renewedKey, at?.millisecondsSinceEpoch.toString());

  Future<void> setEndedIn(String? version) => _write(_endedInKey, version);

  /// Completes with whether the disk has it so.
  Future<bool> setOwner(String? owner) => _write(_ownerKey, owner);

  String? _read(String key) => _written.containsKey(key)
      ? _written[key]
      : _store.peek(_service.storedName, key);

  /// Writes [value], and completes with whether the disk has it. The store does
  /// one write after another, so what was written last is what stays.
  Future<bool> _write(String key, String? value) {
    final wasRefused = _refused.remove(key);
    // Before the data layer is ready nobody knows what is there.
    if (!wasRefused && readable && _read(key) == value) {
      // It may still be on its way.
      return _writes[key] ?? Future.value(true);
    }
    _written[key] = value;
    return _writes[key] = _put(key, value);
  }

  Future<bool> _put(String key, String? value) async {
    try {
      await _store.write(_service.storedName, key, value);
      return true;
    } on Object catch (error) {
      _refused.add(key);
      talker.warning(
        "${_service.title}: the sign-in's mark could not be kept "
        '(${error.runtimeType})',
      );
      return false;
    }
  }
}
