import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/node_codec.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

void main() {
  late Arena arena;
  setUp(() => arena = Arena());
  tearDown(() => arena.releaseAll());

  Object? roundTrip(Object? value) => decodeNode(encodeNode(value, arena).ref);

  /// Bytes as C holds them, with the NUL behind them.
  Pointer<Utf8> cText(List<int> bytes) {
    final text = arena<Uint8>(bytes.length + 1);
    text.asTypedList(bytes.length).setAll(0, bytes);
    text[bytes.length] = 0;
    return text.cast();
  }

  test('nested maps and lists round-trip', () {
    const value = {
      '_name': 'loadfile',
      'on': true,
      'off': false,
      'below zero': -1,
      'largest': 0x7fffffffffffffff,
      'seconds': 12.5,
      'nothing': null,
      'empty list': <Object?>[],
      'empty map': <String, Object?>{},
      'empty text': '',
      'tracks': [
        {'id': 1, 'lang': 'en', 'default': true},
        {'id': 2, 'lang': null},
        [
          [1.5],
          'deep',
        ],
      ],
    };
    expect(roundTrip(value), value);
    for (final single in [null, 'text', true, false, 7, 7.5]) {
      expect(roundTrip(single), single);
    }
  });

  test('a whole double stays a double, an int an int', () {
    // 2 == 2.0, so the round trip above can't tell.
    expect(roundTrip(2.0), isA<double>());
    expect(roundTrip(2), isA<int>());
  });

  test('every kind of value has the number client.h gives it', () {
    for (final (value, format) in [
      (null, 0),
      ('text', 1),
      (true, 3),
      (7, 4),
      (7.5, 5),
      (<Object?>[], 7),
      (<String, Object?>{}, 8),
    ]) {
      expect(encodeNode(value, arena).ref.format, format, reason: '$value');
    }
  });

  test("a map keeps mpv's order", () {
    final list = arena<MpvNodeList>();
    final node = arena<MpvNode>().ref
      ..format = 8
      ..u.list = list;
    list.ref
      ..num = 3
      ..keys = arena<Pointer<Utf8>>(3)
      ..values = arena<MpvNode>(3);
    for (final (i, key) in ['zulu', 'alpha', 'mike'].indexed) {
      list.ref.keys[i] = cText(utf8.encode(key));
      list.ref.values[i]
        ..format = 4
        ..u.int64 = i;
    }
    final decoded = decodeNode(node)! as Map<String, Object?>;
    expect(decoded.keys, ['zulu', 'alpha', 'mike']);
    expect(decoded.values, [0, 1, 2]);
  });

  test('non-ASCII text round-trips', () {
    const value = {
      'शीर्षक': 'नमस्ते',
      'ಶೀರ್ಷಿಕೆ': ['ಕನ್ನಡ', 'עברית', '日本語', '👩‍👩‍👧 é'],
    };
    expect(roundTrip(value), value);
  });

  test('invalid UTF-8 decodes with replacement characters', () {
    // An old file's title in Latin-1: "café".
    final latin1 = cText([0x63, 0x61, 0x66, 0xe9]);
    expect(decodeText(latin1), 'caf\ufffd');

    final node = encodeNode({'title': 'x'}, arena).ref;
    node.u.list.ref.keys[0] = latin1;
    node.u.list.ref.values[0].u.string = latin1;
    expect(decodeNode(node), {'caf\ufffd': 'caf\ufffd'});
  });

  test('a text ends at its first NUL', () {
    expect(roundTrip('ab\u0000cd'), 'ab');
  });

  test('a byte array decodes to bytes', () {
    final memory = arena<Uint8>(4)
      ..asTypedList(4).setAll(0, [0xff, 0, 1, 0x80]);
    final bytes = arena<MpvByteArray>()
      ..ref.data = memory.cast()
      ..ref.size = 4;
    final node = arena<MpvNode>().ref
      ..format = 9
      ..u.bytes = bytes;

    final decoded = decodeNode(node);
    memory[0] = 0; // mpv reuses its memory at once.
    expect(decoded, isA<Uint8List>());
    expect(decoded, [0xff, 0, 1, 0x80]);

    bytes.ref
      ..data = nullptr
      ..size = 0;
    expect(decodeNode(node), isEmpty);
  });

  test('a kind of value this package does not know decodes to null', () {
    // A later mpv may have more, and mpv marks what it can't copy with -1.
    for (final format in [10, -1]) {
      final node = arena<MpvNode>().ref
        ..format = format
        ..u.int64 = 1; // No address: reading it as one would crash.
      expect(decodeNode(node), isNull);
    }
  });

  test('an unsupported value is refused', () {
    for (final value in [
      Duration.zero,
      {1: 'one'},
      [
        {'deep': Object()},
      ],
    ]) {
      expect(() => encodeNode(value, arena), throwsArgumentError);
    }
  });

  test('a refusal does not say the value', () {
    // It can hold an address, and an error ends up in a log.
    expect(
      () => encodeNode([Uri.parse('https://a.example/x')], arena),
      throwsA(
        isA<ArgumentError>().having(
          (e) => '$e',
          'text',
          isNot(contains('a.example')),
        ),
      ),
    );
  });

  test('a command with named arguments has its name in the map', () {
    final node = encodeNamedCommand('osd-overlay', {
      'id': 1,
      'name': 'an argument',
    }, arena);
    expect(decodeNode(node.ref), {
      '_name': 'osd-overlay',
      'id': 1,
      'name': 'an argument',
    });
  });
}
