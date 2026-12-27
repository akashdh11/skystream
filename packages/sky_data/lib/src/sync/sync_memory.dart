import 'dart:convert';
import 'dart:math';

import 'package:meta/meta.dart';

import 'sync_space.dart';

/// What a device is, for its row among a person's devices.
enum SyncDeviceKind {
  phone,
  tablet,
  tv,
  computer;

  static SyncDeviceKind named(Object? name) =>
      values.asNameMap()[name] ?? computer;
}

/// One of the devices that share a space.
@immutable
final class SyncDevice {
  const SyncDevice({
    required this.id,
    required this.name,
    required this.kind,
    this.seenAt,
  });

  /// Chance, made for this space, and nothing of the device.
  final String id;

  /// What a person knows it by, as "Pixel 11 Pro".
  final String name;

  final SyncDeviceKind kind;

  /// When it last told something, by the server's time.
  final DateTime? seenAt;

  Map<String, Object?> toJson() => {
    'i': id,
    'n': name,
    'k': kind.name,
    't': ?seenAt?.millisecondsSinceEpoch,
  };

  static SyncDevice? fromJson(Object? json, {DateTime? seenAt}) {
    if (json case {'i': final String id, 'n': final String name}) {
      return SyncDevice(
        id: id,
        name: name,
        kind: SyncDeviceKind.named(json['k']),
        seenAt: switch (json['t']) {
          final int at => DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
          _ => seenAt,
        },
      );
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is SyncDevice &&
      other.id == id &&
      other.name == name &&
      other.kind == kind &&
      other.seenAt == seenAt;

  @override
  int get hashCode => Object.hash(id, name, kind, seenAt);

  @override
  String toString() => 'SyncDevice(${kind.name})';
}

/// How far this device is in its space. It holds nothing of what somebody
/// watches, and no secret.
@immutable
final class SyncMemory {
  const SyncMemory({
    required this.deviceId,
    this.n = 0,
    this.cursor,
    this.isAlone = true,
    this.hasInvited = false,
    this.isWaiting = false,
    this.hasToldSelf = false,
    this.cameAtMs,
    this.hasToldAll = false,
    this.newerSince,
    this.syncedAt,
    this.others = const [],
    this.addonsWithoutAddress = const {},
  });

  /// For a device that comes into a space anew.
  factory SyncMemory.fresh({bool isWaiting = false}) {
    final random = Random.secure();
    return SyncMemory(
      deviceId: [
        for (var i = 0; i < 8; i++)
          random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ].join(),
      isAlone: !isWaiting,
      isWaiting: isWaiting,
    );
  }

  /// This device among the others.
  final String deviceId;

  /// The last bundle of the space that this device has taken in.
  final int n;

  /// Up to where this device has told what was changed on it.
  final String? cursor;

  /// Whether no second device has come yet: then there is nothing to do.
  final bool isAlone;

  /// Whether a code may have been given, so that one can come.
  final bool hasInvited;

  /// Whether it has joined and still has to take in what the others have,
  /// before it tells anything of its own.
  final bool isWaiting;

  /// Whether the others have heard its name.
  final bool hasToldSelf;

  /// When it came into the space, by the server's time, or null before that. What
  /// was deleted here until then was meant for this device alone: the others are
  /// never told.
  final int? cameAtMs;

  /// Whether all that was here has been told, and only changes are left.
  final bool hasToldAll;

  /// The app's version that has met something of a newer one, which it couldn't
  /// read. Such a device never puts what it knows in the place of the log.
  final String? newerSince;

  /// When the last round went well, by this device's clock.
  final DateTime? syncedAt;

  /// The other devices.
  final List<SyncDevice> others;

  /// The names of the add-ons that have to be added here by hand.
  final Set<String> addonsWithoutAddress;

  SyncMemory copyWith({
    int? n,
    String? Function()? cursor,
    bool? isAlone,
    bool? hasInvited,
    bool? isWaiting,
    bool? hasToldSelf,
    int? cameAtMs,
    bool? hasToldAll,
    String? Function()? newerSince,
    DateTime? syncedAt,
    List<SyncDevice>? others,
    Set<String>? addonsWithoutAddress,
  }) => SyncMemory(
    deviceId: deviceId,
    n: n ?? this.n,
    cursor: cursor == null ? this.cursor : cursor(),
    isAlone: isAlone ?? this.isAlone,
    hasInvited: hasInvited ?? this.hasInvited,
    isWaiting: isWaiting ?? this.isWaiting,
    hasToldSelf: hasToldSelf ?? this.hasToldSelf,
    cameAtMs: cameAtMs ?? this.cameAtMs,
    hasToldAll: hasToldAll ?? this.hasToldAll,
    newerSince: newerSince == null ? this.newerSince : newerSince(),
    syncedAt: syncedAt ?? this.syncedAt,
    others: others ?? this.others,
    addonsWithoutAddress: addonsWithoutAddress ?? this.addonsWithoutAddress,
  );

  /// With [device] among the [others], as it was last seen.
  SyncMemory withDevice(SyncDevice device) {
    if (device.id == deviceId) return this;
    final before = others.where((one) => one.id == device.id).firstOrNull;
    final (was, now) = (before?.seenAt, device.seenAt);
    if (was != null && (now == null || !now.isAfter(was))) return this;
    return copyWith(
      others: [
        for (final one in others)
          if (one.id != device.id) one,
        device,
      ],
    );
  }

  /// Without the one that has left.
  SyncMemory withoutDevice(String id) => copyWith(
    others: [
      for (final one in others)
        if (one.id != id) one,
    ],
  );

  String toText() => jsonEncode({
    'id': deviceId,
    'n': n,
    'cursor': ?cursor,
    'alone': isAlone,
    'invited': hasInvited,
    'waiting': isWaiting,
    'told': hasToldSelf,
    'came': ?cameAtMs,
    'all': hasToldAll,
    'newer': ?newerSince,
    'synced': ?syncedAt?.millisecondsSinceEpoch,
    'others': [for (final one in others) one.toJson()],
    'addons': addonsWithoutAddress.toList(),
  });

  /// The memory in [text], or null when it can't be read.
  static SyncMemory? fromText(String text) {
    try {
      if (jsonDecode(text)
          case {'id': final String id, 'n': final int n} && final json) {
        return SyncMemory(
          deviceId: id,
          n: n,
          cursor: json['cursor'] as String?,
          isAlone: json['alone'] == true,
          hasInvited: json['invited'] == true,
          isWaiting: json['waiting'] == true,
          hasToldSelf: json['told'] == true,
          cameAtMs: json['came'] as int?,
          hasToldAll: json['all'] == true,
          newerSince: json['newer'] as String?,
          syncedAt: switch (json['synced']) {
            final int at => DateTime.fromMillisecondsSinceEpoch(at),
            _ => null,
          },
          others: [
            for (final one in json['others'] as List<Object?>? ?? const [])
              ?SyncDevice.fromJson(one),
          ],
          addonsWithoutAddress: {
            ...(json['addons'] as List<Object?>? ?? const []).cast<String>(),
          },
        );
      }
    } on FormatException {
      // As below.
    } on TypeError {
      // As below.
    }
    return null;
  }
}

/// Where a device keeps its space and how far it is.
abstract interface class SyncShelf {
  /// The space this device is in, or null for none. It fails where the secure
  /// store won't say.
  Future<SyncSpace?> space();

  /// How far it is in it; null when nothing is known.
  SyncMemory? memory();

  /// Keeps both, for a device that comes into [space].
  Future<void> begin(SyncSpace space, SyncMemory memory);

  Future<void> keep(SyncMemory memory);

  /// Forgets both. What was synced stays.
  Future<void> clear();
}

/// A [SyncShelf] that lasts as long as the process, for tests.
final class InMemorySyncShelf implements SyncShelf {
  SyncSpace? _space;
  SyncMemory? _memory;

  @override
  Future<SyncSpace?> space() async => _space;

  @override
  SyncMemory? memory() => _memory;

  @override
  Future<void> begin(SyncSpace space, SyncMemory memory) async {
    _space = space;
    _memory = memory;
  }

  @override
  Future<void> keep(SyncMemory memory) async => _memory = memory;

  @override
  Future<void> clear() async => _space = _memory = null;
}
