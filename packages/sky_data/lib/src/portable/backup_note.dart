import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'plain_addon_address.dart' show withUntold;
import 'portable_fields.dart';
import 'portable_record.dart';

/// One word on a thing: that it was made [body] at [atMs], or deleted where that is
/// null, by a person or by a restore of a backup.
@immutable
final class Layer {
  const Layer({
    required this.atMs,
    required this.body,
    this.restore,
    this.isMerged = false,
    this.lacksFormer = false,
  });

  /// What [record] says, held to [nowMs]: another device's word where it
  /// [isMerged]. The lock of a profile isn't among it: that has a time of its own,
  /// and no hash of a PIN stands beside a mark.
  Layer.of(PortableRecord record, {required int nowMs, this.isMerged = false})
    : atMs = record.changedAtMs > nowMs ? nowMs : record.changedAtMs,
      body = record.kind == PortableKind.profile && record.body != null
          ? {
              for (final MapEntry(:key, :value) in record.body!.entries)
                if (key != PortableFields.lock &&
                    key != PortableFields.lockedAt)
                  key: value,
            }
          : record.body,
      restore = record.restore,
      lacksFormer = false;

  /// The restore whose word it is, by its id, or null for a person's.
  final String? restore;

  final int atMs;
  final Map<String, Object?>? body;

  /// Whether another device has told it.
  final bool isMerged;

  /// Whether this device has made that restore itself, over something that was here:
  /// that isn't kept beside the thing, for the file of the undo has it.
  final bool lacksFormer;

  bool get isDeleted => body == null;

  /// Whether it lies over [other]: the newer one does, and of two that say the same
  /// of the same moment a restore's. Each device comes to the same.
  bool isOver(Layer other) {
    if (_winsOver(other)) return true;
    if (other._winsOver(this)) return false;
    return (restore ?? '').compareTo(other.restore ?? '') > 0;
  }

  bool _winsOver(Layer other) =>
      PortableRecord.wins(atMs, body, over: other.atMs, other.body);

  /// It as this device's own word, which it tells the others.
  Layer get own =>
      Layer(atMs: atMs, body: body, restore: restore, lacksFormer: lacksFormer);

  /// It at [most] at the latest.
  Layer heldTo(int most) => atMs <= most ? this : _with(atMs: most);

  /// It in the place of [former], with the addresses that were never told of what
  /// that has: whoever says something newer can't know of them.
  Layer _after(Layer former) => switch ((former.body, body)) {
    (final before?, final now?) => _with(body: withUntold(before, now)),
    _ => this,
  };

  Layer _with({int? atMs, Map<String, Object?>? body}) => Layer(
    atMs: atMs ?? this.atMs,
    body: body ?? this.body,
    restore: restore,
    isMerged: isMerged,
    lacksFormer: lacksFormer,
  );

  /// It as the word of [next].
  Layer _by(String next) => Layer(
    atMs: atMs,
    body: body,
    restore: next,
    isMerged: isMerged,
    lacksFormer: lacksFormer,
  );

  /// It as a person's word.
  Layer get settled => Layer(atMs: atMs, body: body, isMerged: isMerged);

  List<Object?> _toJson() => [atMs, restore, _flags, body];

  int get _flags => (isMerged ? 1 : 0) + (lacksFormer ? 2 : 0);

  static Layer? _fromJson(Object? json) => switch (json) {
    [
      final int atMs,
      final String? restore,
      final int flags,
      final Map<String, Object?>? body,
    ] =>
      Layer(
        atMs: atMs,
        body: body,
        restore: restore,
        isMerged: flags.isOdd,
        lacksFormer: flags & 2 != 0,
      ),
    _ => null,
  };
}

/// Everything that was said of one thing and may still count, the newest first: that
/// one stands. There is one word of each restore at most, and one of a person at the
/// bottom, for that stands whatever becomes of the restores before it.
///
/// So the undo of a restore takes its word out, on each device, and what is the
/// newest then stands.
@immutable
final class Pile {
  const Pile(this.layers);

  final List<Layer> layers;

  /// What stands, or null where nothing is known.
  Layer? get top => layers.firstOrNull;

  bool has(String restore) => layers.any((one) => one.restore == restore);

  /// It with [coming] in its place. The same object where that changes nothing.
  Pile lay(Layer coming) {
    final former = layers.firstWhereOrNull(
      (one) => one.restore == coming.restore,
    );
    if (former != null && !coming._winsOver(former)) return this;
    final others = layers.where((one) => !identical(one, former)).toList();
    final below = others.indexWhere(coming.isOver);
    // Beneath a person's word.
    if (below < 0 && others.isNotEmpty && others.last.restore == null) {
      return this;
    }
    others.insert(
      below < 0 ? others.length : below,
      former == null ? coming : coming._after(former),
    );
    return Pile._ending(others);
  }

  /// It without anything below a person's word.
  factory Pile._ending(List<Layer> layers) {
    final last = layers.indexWhere((one) => one.restore == null);
    return Pile(last < 0 ? layers : layers.sublist(0, last + 1));
  }

  /// It once the restore [restore] of this device has made [body] of the thing at
  /// [atMs]. One that had broken off and is made once more keeps what it had found.
  Pile write(
    String restore, {
    required int atMs,
    required Map<String, Object?>? body,
  }) {
    final before = layers.firstWhereOrNull((one) => one.restore == restore);
    final isOwnHere = switch (top) {
      Layer(restore: null, isDeleted: false) => before == null,
      _ => false,
    };
    return Pile([
      Layer(
        atMs: atMs,
        body: body,
        restore: restore,
        lacksFormer: before?.lacksFormer ?? isOwnHere,
      ),
      if (!isOwnHere) ...layers.where((one) => !identical(one, before)),
    ]);
  }

  /// It without the word of [restore], which is undone. [former] is what was here
  /// before it by the file of the undo, on the device that has made it.
  ///
  /// What comes to light is told as this device's own if [tells]: another one may
  /// not have it any more, or never had.
  Pile without(String restore, {required bool tells, Layer? former}) {
    final gone = layers.firstWhereOrNull((one) => one.restore == restore);
    if (gone == null) return this;
    var rest = Pile(layers.where((one) => !identical(one, gone)).toList());
    if (gone.lacksFormer && former != null) rest = rest.lay(former);
    if (!tells || !identical(gone, top) || rest.layers.isEmpty) return rest;
    return Pile([rest.top!.own, ...rest.layers.skip(1)]);
  }

  /// It once nobody undoes [restore] any more: its word is a person's.
  Pile settle(String restore) => has(restore)
      ? Pile._ending([
          for (final one in layers) one.restore == restore ? one.settled : one,
        ])
      : this;

  /// It once what [restore] has said is the word of [next].
  Pile handOn(String restore, String next) => Pile([
    for (final one in layers) one.restore == restore ? one._by(next) : one,
  ]);

  /// What stands beside the mark of what is on [top].
  BackupNote? get note => switch (top) {
    Layer(:final restore?, :final lacksFormer) => BackupNote(
      restore,
      lacksFormer: lacksFormer,
      under: layers.sublist(1),
    ),
    _ => null,
  };
}

/// What stands beside the mark of a thing that a restore has written, on this device
/// or on another one, for as long as nobody touches it: which restore, and what lies
/// under that. Whatever a person does writes the mark anew, without it.
@immutable
final class BackupNote {
  const BackupNote(
    this.restore, {
    this.lacksFormer = false,
    this.under = const [],
  });

  final String restore;

  /// As [Layer.lacksFormer].
  final bool lacksFormer;

  /// The rest of the [Pile].
  final List<Layer> under;

  /// It without what somebody has deleted on this device alone: once it has met
  /// others, that was said of its own things and is told to nobody.
  BackupNote get withoutOwnDeletion => BackupNote(
    restore,
    lacksFormer: lacksFormer,
    under: [
      for (final one in under)
        if (!one.isDeleted || one.isMerged || one.restore != null) one,
    ],
  );

  /// The one that [text] stands for, or null for one that can't be read.
  static BackupNote? parse(String text) {
    try {
      if (jsonDecode(text) case {'r': final String restore} && final json) {
        return BackupNote(
          restore,
          lacksFormer: json['f'] == 1,
          under: switch (json['u']) {
            final List<Object?> under => [
              for (final one in under) ?Layer._fromJson(one),
            ],
            _ => const [],
          },
        );
      }
    } on FormatException {
      // As none.
    }
    return null;
  }

  String get text => jsonEncode({
    'r': restore,
    if (lacksFormer) 'f': 1,
    if (under.isNotEmpty) 'u': [for (final one in under) one._toJson()],
  });

  /// The [restore] of the one that [text] stands for, without the rest of it.
  static String? restoreIn(String text) => _start.firstMatch(text)?[1];

  static final RegExp _start = RegExp(r'^\{"r":"([0-9a-f]+)"');

  /// How the text begins of one whose restore is [restore], and how any of it is
  /// found that lies under another one, for SQL.
  static String startOf(String restore) => '{"r":"$restore"%';
  static String anywhere(String restore) => '%"$restore"%';

  /// Whether anything lies under a thing, and the column without that, as SQL.
  static const String hasUnderSql = "backup LIKE '%\"u\":%'";
  static const String bareSql = "json_remove(backup, '\$.u')";
}
