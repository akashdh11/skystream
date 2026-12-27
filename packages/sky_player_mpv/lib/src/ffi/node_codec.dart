import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'structs.dart';

/// A Dart value as mpv takes it: null, a String, bool, int or double, or a List
/// or Map of them, a Map with Strings as its keys. Throws an [ArgumentError] for
/// anything else.
///
/// It lives in [arena]. mpv copies what it gets, so the arena can go as soon as
/// the call is made. A String ends at its first NUL, as any string does in C.
Pointer<MpvNode> encodeNode(Object? value, Arena arena) {
  final node = arena<MpvNode>();
  _encode(value, node.ref, arena);
  return node;
}

/// A command whose arguments have names, as one node.
Pointer<MpvNode> encodeNamedCommand(
  String name,
  Map<String, Object?> args,
  Arena arena,
) => encodeNode({'_name': name, ...args}, arena);

/// The Dart value of a node, copied, since the node is mpv's. A map keeps mpv's
/// order. Null for a kind of value this package doesn't know.
Object? decodeNode(MpvNode node) => switch (node.format) {
  MpvFormat.string => decodeText(node.u.string),
  MpvFormat.flag => node.u.flag != 0,
  MpvFormat.int64 => node.u.int64,
  MpvFormat.float64 => node.u.float64,
  MpvFormat.nodeArray => _decodeArray(node.u.list.ref),
  MpvFormat.nodeMap => _decodeMap(node.u.list.ref),
  MpvFormat.byteArray => _decodeBytes(node.u.bytes.ref),
  _ => null,
};

/// A text of mpv's. Many come from a file or a server and are not always UTF-8:
/// what can't be read becomes a replacement character.
String decodeText(Pointer<Utf8> text) => utf8.decode(
  text.cast<Uint8>().asTypedList(text.length),
  allowMalformed: true,
);

void _encode(Object? value, MpvNode node, Arena arena) {
  switch (value) {
    case null:
      node.format = MpvFormat.none;
    case String():
      node.format = MpvFormat.string;
      node.u.string = value.toNativeUtf8(allocator: arena);
    case bool():
      node.format = MpvFormat.flag;
      node.u.flag = value ? 1 : 0;
    case int():
      node.format = MpvFormat.int64;
      node.u.int64 = value;
    case double():
      node.format = MpvFormat.float64;
      node.u.float64 = value;
    case List<Object?>():
      node.format = MpvFormat.nodeArray;
      node.u.list = _encodeList(value, arena);
    case Map<Object?, Object?>():
      node.format = MpvFormat.nodeMap;
      node.u.list = _encodeList(value.values, arena)
        ..ref.keys = _encodeKeys(value.keys, arena);
    default:
      throw _refused(value);
  }
}

Pointer<MpvNodeList> _encodeList(Iterable<Object?> values, Arena arena) {
  final nodes = arena<MpvNode>(values.length);
  for (final (i, value) in values.indexed) {
    _encode(value, nodes[i], arena);
  }
  return arena<MpvNodeList>()
    ..ref.num = values.length
    ..ref.values = nodes;
}

Pointer<Pointer<Utf8>> _encodeKeys(Iterable<Object?> keys, Arena arena) {
  final texts = arena<Pointer<Utf8>>(keys.length);
  for (final (i, key) in keys.indexed) {
    if (key is! String) throw _refused(key);
    texts[i] = key.toNativeUtf8(allocator: arena);
  }
  return texts;
}

/// Names the type only: the value can hold an address.
ArgumentError _refused(Object? value) =>
    ArgumentError('mpv takes no ${value.runtimeType} here');

List<Object?> _decodeArray(MpvNodeList list) => [
  for (var i = 0; i < list.num; i++) decodeNode(list.values[i]),
];

Map<String, Object?> _decodeMap(MpvNodeList list) => {
  for (var i = 0; i < list.num; i++)
    decodeText(list.keys[i]): decodeNode(list.values[i]),
};

Uint8List _decodeBytes(MpvByteArray bytes) =>
    Uint8List.fromList(bytes.data.cast<Uint8>().asTypedList(bytes.size));
