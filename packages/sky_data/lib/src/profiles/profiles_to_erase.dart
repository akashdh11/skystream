import '../prefs/pref_keys.dart';
import '../prefs/preferences.dart';
import 'profile.dart';
import 'profile_names.dart';

/// The note of the profiles whose things are being deleted
/// ([PrefKeys.profilesToErase]), kept in the device's settings.
extension ProfilesToErase on Preferences {
  /// Those of which something may be left. Never the first one, whose file is
  /// everybody's.
  Set<String> get profilesToErase => {
    for (final id in peek(PrefKeys.profilesToErase))
      if (id != Profile.firstId && ProfileNames.isId(id)) id,
  };

  /// Notes that everything of the profiles [ids] is about to go. When that can't
  /// be stored it isn't noted here either, and this fails.
  Future<void> noteErase(Iterable<String> ids) async {
    final before = profilesToErase;
    final after = {...before, ...ids}..remove(Profile.firstId);
    if (after.length == before.length) return;
    try {
      await _store(after);
    } on Object {
      _store(before).ignore();
      rethrow;
    }
  }

  /// Nothing is left of the profile [id], or it is there again. When that can't be
  /// stored, the next start finds it out by itself.
  Future<void> noteErased(String id) async {
    final left = profilesToErase;
    if (!left.remove(id)) return;
    try {
      await _store(left);
    } on Object {
      // See above.
    }
  }

  Future<void> _store(Set<String> ids) =>
      setRaw(PrefKeys.profilesToErase.name, ids.isEmpty ? null : ids.toList());
}
