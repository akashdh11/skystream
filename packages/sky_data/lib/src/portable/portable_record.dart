import 'dart:convert' show jsonEncode;

import 'package:meta/meta.dart';

import 'portable_fields.dart';

/// What a [PortableRecord] is of. The name is what stands in a file and in a
/// bundle, so none is ever renamed.
enum PortableKind {
  /// A profile: its name, its picture, its place and the lock of its PIN. Its
  /// deletion stands for that of everything it had.
  profile(isPersonal: false),

  /// A title in the history, by its address: what it is, the place in it, the
  /// episode, and whether it was finished.
  title(isPersonal: true),

  /// An episode's place, by its address.
  episode(isPersonal: true),

  /// Whether an episode was marked watched or not watched by hand.
  watched(isPersonal: true),

  /// A bookmark, by its title's address.
  bookmark(isPersonal: true),

  /// A collection: its name, and its place among them.
  collection(isPersonal: true),

  /// That a title is in a collection, and at which place.
  collectionTitle(isPersonal: true),

  /// Something that was searched for.
  search(isPersonal: true),

  /// One setting, by its name: a person's own with a profile, and without one
  /// everybody's (`settingHomes`).
  setting(isPersonal: false),

  /// A place that extensions come from. A removed one is one too: it says that it
  /// is not to come back, and holds a hash in place of its address.
  repository(isPersonal: false),

  /// An extension: whether it is installed, on, and held at its version.
  extension(isPersonal: false),

  /// What an extension has stored, or was set to.
  extensionData(isPersonal: false),

  /// A sign-in, a password or a key.
  secret(isPersonal: false),

  /// That a restore of a backup was undone, by the restore's id: what it had written
  /// goes on each device ([PortableRecord.restore]). For a sync alone.
  undone(isPersonal: false);

  const PortableKind({required this.isPersonal});

  /// Whether each record of it belongs to a profile. [setting] and [secret] have
  /// some that do and some that don't.
  final bool isPersonal;

  static PortableKind? named(String name) => values.asNameMap()[name];
}

/// Where records go. It decides what stands in them, so that nobody has to take
/// a key out of one.
enum PortableScope {
  /// To the person's other devices, sealed. No searches, no sign-ins and keys, no
  /// data of extensions, and only the settings that aren't of one device. Of the
  /// addresses of Stremio add-ons only those that can't hold anything of a
  /// person's (`isPlainAddonAddress`).
  sync,

  /// Into a file that anybody can read. As [sealedFile], but without anything
  /// that a key can stand in: no [PortableKind.secret] and
  /// [PortableKind.extensionData], no setting that is a key, no address of a
  /// Stremio add-on, neither in its repository nor in the history, and no lock of
  /// a profile.
  openFile,

  /// Into a file that a password seals: everything that travels at all.
  sealedFile;

  /// Whether records of [kind] go there.
  bool holds(PortableKind kind) => switch (kind) {
    PortableKind.search => this != sync,
    PortableKind.secret || PortableKind.extensionData => this == sealedFile,
    PortableKind.undone => this == sync,
    _ => true,
  };
}

/// What names a record among all others: its kind, its profile and its key.
typedef PortableId = (PortableKind, String?, String);

/// One thing that the app knows of somebody or of itself, as it goes into a
/// backup or to another device: the same shape for all.
///
/// **What never travels:** downloads, caches, the last link of a film
/// (it can hold a debrid service's key, and is dead elsewhere), and the settings
/// of one device.
@immutable
final class PortableRecord {
  const PortableRecord({
    required this.kind,
    required this.key,
    required this.changedAtMs,
    this.profile,
    this.body,
    this.restore,
  });

  final PortableKind kind;

  /// The id of the profile whose it is, or null for what everybody shares.
  final String? profile;

  /// What it is of, within its kind and profile. It never holds an add-on's
  /// address, but what a person watches can be told from it: seal it, and never
  /// log it.
  final String key;

  /// When it was changed, in milliseconds since the epoch, by the time that was
  /// told with the last `now`.
  final int changedAtMs;

  /// Its fields, or null when it was deleted. Only text, numbers, truth values,
  /// lists and maps of them.
  ///
  /// A field that isn't there leaves what the other side has; one that is null
  /// empties it.
  final Map<String, Object?>? body;

  /// The restore of a backup that has made it so, by its id, or null for what a
  /// person did. Whoever is told that it was undone takes that back. In a sync
  /// alone.
  final String? restore;

  bool get isDeleted => body == null;

  /// Whether it stands in a file for a profile that isn't in it, for want of its
  /// PIN: it says nothing but that, and is no line of a list. Hand it on to
  /// `PortableRecords.restore`, which would take the profile for one that wasn't
  /// there.
  bool get isLeftOut =>
      kind == PortableKind.profile && body?[PortableFields.leftOut] == true;

  /// The same thing, changed at [changedAtMs] to [body].
  PortableRecord at(int changedAtMs, Map<String, Object?>? body) =>
      PortableRecord(
        kind: kind,
        key: key,
        profile: profile,
        changedAtMs: changedAtMs,
        body: body,
        restore: restore,
      );

  /// It as the word of [restore], or of a person for null.
  PortableRecord by(String? restore) => PortableRecord(
    kind: kind,
    key: key,
    profile: profile,
    changedAtMs: changedAtMs,
    body: body,
    restore: restore,
  );

  Map<String, Object?> toJson() => {
    'k': kind.name,
    'p': ?profile,
    'i': key,
    't': changedAtMs,
    'r': ?restore,
    'b': ?body,
  };

  /// The record in [json], or null for one that can't be read: of a kind that a
  /// newer app has made, or damaged. Count those; whoever has met one doesn't
  /// know everything ([MergeOutcome.unknown]).
  static PortableRecord? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final kind = switch (json['k']) {
      final String name => PortableKind.named(name),
      _ => null,
    };
    final (key, profile, at, body, restore) = (
      json['i'],
      json['p'],
      json['t'],
      json['b'],
      json['r'],
    );
    if (kind == null ||
        key is! String ||
        key.isEmpty ||
        at is! int ||
        profile is! String? ||
        body is! Map<String, Object?>? ||
        restore is! String? ||
        restore != null && !isRestore(restore) ||
        (kind == PortableKind.undone && !isRestore(key)) ||
        (kind.isPersonal && profile == null)) {
      return null;
    }
    return PortableRecord(
      kind: kind,
      key: key,
      profile: profile,
      changedAtMs: at,
      body: body,
      restore: restore,
    );
  }

  /// Whether [id] can be that of a restore.
  static bool isRestore(String id) => _restoreShape.hasMatch(id);

  static final RegExp _restoreShape = RegExp(r'^[0-9a-f]{16}$');

  /// What names it among all others.
  PortableId get id => (kind, profile, key);

  /// Whether it wins over [other], one of the same thing, when both are held to
  /// [nowMs]: the newer one does. Of two from the same moment one that is there
  /// wins over a deletion, and else the one whose text is greater, so that every
  /// device comes to the same. What not every device has, as an add-on's address, a
  /// lock and whether an extension is installed, counts for nothing there.
  bool winsOver(PortableRecord other, {required int nowMs}) {
    int held(int at) => at > nowMs ? nowMs : at;
    return wins(
      held(changedAtMs),
      body,
      over: held(other.changedAtMs),
      other.body,
    );
  }

  /// [winsOver] for one that was made [body] at [atMs], and another one that was
  /// made [other] at [over].
  static bool wins(
    int atMs,
    Map<String, Object?>? body,
    Map<String, Object?>? other, {
    required int over,
  }) {
    if (atMs != over) return atMs > over;
    if (body == null || other == null) return body != null && other == null;
    return textOf(
          body,
          withOwn: false,
        ).compareTo(textOf(other, withOwn: false)) >
        0;
  }

  /// [body] as text that is the same for the same fields, in whatever order, and
  /// without those that not every device has unless [withOwn].
  static String textOf(Map<String, Object?> body, {bool withOwn = true}) =>
      jsonEncode(
        _sorted({
          for (final MapEntry(key: name, :value) in body.entries)
            if (withOwn || !PortableFields.own.contains(name)) name: value,
        }),
      );

  static Object? _sorted(Object? value) => switch (value) {
    final Map<String, Object?> map => {
      for (final name in map.keys.toList()..sort()) name: _sorted(map[name]),
    },
    final List<Object?> list => [for (final item in list) _sorted(item)],
    // iOS gives a stored 26.0 back as 26, and that is no change.
    final double number
        when number == number.truncateToDouble() && number.abs() < 1e15 =>
      number.toInt(),
    _ => value,
  };

  /// The kind alone: the rest says what somebody watches.
  @override
  String toString() =>
      'PortableRecord(${kind.name}${isDeleted ? ', deleted' : ''})';
}
