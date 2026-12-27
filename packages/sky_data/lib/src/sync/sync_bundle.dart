import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:meta/meta.dart';

import '../portable/portable_record.dart';
import '../seal/code.dart';
import '../seal/seal_key.dart';
import 'sync_memory.dart';

/// The number of the form in which a bundle is written. A device that meets a
/// higher one leaves it, and knows that it doesn't know everything.
const int kSyncForm = 1;

/// Who tells a bundle, and what of the others.
@immutable
final class SyncHead {
  const SyncHead({
    required this.device,
    this.others = const [],
    this.isLeaving = false,
  });

  final SyncDevice device;

  /// In a copy of everything: the devices that the one who wrote it knows.
  final List<SyncDevice> others;

  /// Whether [device] says goodbye.
  final bool isLeaving;

  Map<String, Object?> toJson() => {
    'v': kSyncForm,
    'd': device.toJson(),
    if (others.isNotEmpty) 'ds': [for (final one in others) one.toJson()],
    if (isLeaving) 'bye': true,
  };
}

/// A piece of a bundle, open.
@immutable
final class SyncPiece {
  const SyncPiece({
    this.head,
    this.records = const [],
    this.unknown = 0,
    this.isNewer = false,
  });

  /// Only the first piece has one.
  final SyncHead? head;

  final List<PortableRecord> records;

  /// How many records of kinds this app doesn't know were among them.
  final int unknown;

  /// Whether the bundle is of a newer form, and nothing of it could be read.
  final bool isNewer;
}

/// Writes a bundle: a name of its own, by chance, and pieces, each packed and
/// sealed by itself so that a TV never holds all of it, with dots between them.
/// The first has the head. Everything heavy is done in an isolate.
final class SyncBundleWriter {
  /// With [isCopy] it is one of everything, and can't be passed off as news.
  SyncBundleWriter(this._key, this._head, {this._isCopy = false});

  final SealKey _key;
  final SyncHead _head;
  final bool _isCopy;
  final List<List<int>> _packed = [];

  /// Adds a piece with [records], and answers how many letters each of them is
  /// before it is packed.
  Future<List<int>> add(List<PortableRecord> records) async {
    final head = _packed.isEmpty ? _head : null;
    final (piece, lengths) = await Isolate.run(() => _pack(head, records));
    _packed.add(piece);
    return lengths;
  }

  /// The whole bundle, sealed.
  Future<String> close() async {
    if (_packed.isEmpty) await add(const []);
    final (key, packed, isCopy) = (_key, _packed, _isCopy);
    return Isolate.run(() => _seal(key, packed, isCopy: isCopy));
  }

  static (List<int>, List<int>) _pack(
    SyncHead? head,
    List<PortableRecord> records,
  ) {
    final texts = [for (final record in records) jsonEncode(record.toJson())];
    final about = [
      for (final MapEntry(:key, :value) in {...?head?.toJson()}.entries)
        '${jsonEncode(key)}:${jsonEncode(value)},',
    ];
    return (
      gzip.encode(utf8.encode('{${about.join()}"r":[${texts.join(',')}]}')),
      [for (final text in texts) text.length],
    );
  }

  static String _seal(
    SealKey key,
    List<List<int>> packed, {
    required bool isCopy,
  }) {
    final name = newCode(16);
    return [
      name,
      for (final (i, piece) in packed.indexed)
        key.seal(piece, of: _place(name, i, packed.length, isCopy: isCopy)),
    ].join('.');
  }
}

/// What a piece is bound to: a bundle can't be cut short, put together of two, or
/// passed off as the other sort.
String _place(String name, int i, int of, {required bool isCopy}) =>
    'sync ${isCopy ? 'copy' : 'news'} $name ${i + 1}/$of';

/// Opens the bundle [sealed], piece by piece. Throws [SealBroken].
Stream<SyncPiece> openSyncBundle(
  SealKey key,
  String sealed, {
  bool isCopy = false,
}) async* {
  final [name, ...pieces] = sealed.split('.');
  if (pieces.isEmpty) throw const SealBroken();
  for (final (i, piece) in pieces.indexed) {
    final place = _place(name, i, pieces.length, isCopy: isCopy);
    final open = await Isolate.run(() => _open(key, piece, place));
    yield open;
    if (open.isNewer) return;
  }
}

SyncPiece _open(SealKey key, String piece, String place) {
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(gzip.decode(key.open(piece, of: place))));
  } on FormatException {
    // Not of this app's making.
    throw const SealBroken();
  }
  if (json is! Map<String, Object?>) throw const SealBroken();
  if (json['v'] case final int form when form > kSyncForm) {
    return const SyncPiece(isNewer: true);
  }
  final records = <PortableRecord>[];
  var unknown = 0;
  for (final one in json['r'] as List<Object?>? ?? const []) {
    if (PortableRecord.fromJson(one) case final record?) {
      records.add(record);
    } else {
      unknown++;
    }
  }
  final device = SyncDevice.fromJson(json['d']);
  return SyncPiece(
    head: device == null
        ? null
        : SyncHead(
            device: device,
            isLeaving: json['bye'] == true,
            others: [
              for (final one in json['ds'] as List<Object?>? ?? const [])
                ?SyncDevice.fromJson(one),
            ],
          ),
    records: records,
    unknown: unknown,
  );
}
