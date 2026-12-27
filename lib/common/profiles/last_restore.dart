import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, immutable;
import 'package:sky_data/sky_data.dart' show PortableKind;

/// What was here before the last backup was restored, so that it can be undone.
///
/// **It is in memory alone, and never on the disk,** since the sign-ins are in
/// it. So it is gone with the app. It outlives the app's pages, which start anew
/// after a restore that brings sign-ins.
///
/// **Whoever deletes something for good sees to it first,** since it could be
/// brought back with this: Reset Data drops all of it ([forget]), and a profile
/// whose PIN was forgotten, which would then stand open, is taken out
/// ([leaveOut]).
@immutable
final class LastRestore {
  /// The records of the [profiles], of the kinds [kinds], as they were.
  const LastRestore({
    required this.packed,
    required this.kinds,
    required this.profiles,
    required this.leavesSecrets,
    this.isUnfinished = false,
    this.signedIn = const {},
  });

  static final ValueNotifier<LastRestore?> _kept = ValueNotifier(null);

  /// It, or null when there is none to undo.
  static ValueListenable<LastRestore?> get last => _kept;

  /// Keeps [restore], in place of the one before.
  static void keep(LastRestore restore) => _kept.value = restore;

  /// Drops it.
  static void forget() => _kept.value = null;

  /// Takes the profile [id] out of it: no undo changes that one any more.
  static void leaveOut(String id) {
    final last = _kept.value;
    if (last == null) return;
    keep(last.copyWith(profiles: last.profiles.difference({id})));
  }

  /// Somebody has signed in, or given another key, that lies under [name] in the
  /// secure store: the undo leaves it as it is. Not for one that the app has renewed
  /// by itself.
  static void noteSignIn(String name) => _noteSignedIn((all) => {...all, name});

  /// Somebody has signed out there again: the undo brings back who was signed in
  /// before the restore.
  static void noteSignOut(String name) =>
      _noteSignedIn((all) => all.difference({name}));

  static void _noteSignedIn(Set<String> Function(Set<String> all) of) {
    final last = _kept.value;
    if (last == null) return;
    keep(last.copyWith(signedIn: of(last.signedIn)));
  }

  /// The records, as the backup feature packs them.
  final Uint8List packed;

  /// The kinds that the restore has changed.
  final Set<PortableKind> kinds;

  /// The ids of the profiles that it has changed. There may be records of others
  /// in [packed], which don't count.
  final Set<String> profiles;

  /// Whether the sign-ins stay as the restore left them, because the device's
  /// store didn't give all of them before it.
  final bool leavesSecrets;

  /// Whether the restore, or its undo, isn't through, or broke off: what is on
  /// the device is then neither what was there nor what was to come. The next
  /// restore must not take it for what was there.
  final bool isUnfinished;

  /// The names in the secure store of the sign-ins and keys that somebody has given
  /// since ([noteSignIn]). Nothing of what lies there.
  final Set<String> signedIn;

  /// Whether it has what was there of [kind], for the profile [whose] or for
  /// nobody.
  bool covers(PortableKind kind, String? whose) =>
      kinds.contains(kind) && (whose == null || profiles.contains(whose));

  /// It with something changed.
  LastRestore copyWith({
    Set<String>? profiles,
    bool? isUnfinished,
    Set<String>? signedIn,
  }) => LastRestore(
    packed: packed,
    kinds: kinds,
    profiles: profiles ?? this.profiles,
    leavesSecrets: leavesSecrets,
    isUnfinished: isUnfinished ?? this.isUnfinished,
    signedIn: signedIn ?? this.signedIn,
  );
}
