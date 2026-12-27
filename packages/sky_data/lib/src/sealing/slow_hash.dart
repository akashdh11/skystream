import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart'
    show Argon2BytesGenerator, Argon2Parameters;

/// 32 bytes out of a [secret] that a person types, slow to make on purpose, so
/// that trying many takes long: Argon2id (RFC 9106).
Uint8List slowHash(
  String secret, {
  required Uint8List salt,
  required int memoryKiB,
  required int passes,
}) =>
    (Argon2BytesGenerator()..init(
          Argon2Parameters(
            Argon2Parameters.ARGON2_id,
            salt,
            desiredKeyLength: 32,
            memory: memoryKiB,
            iterations: passes,
          ),
        ))
        .process(utf8.encode(secret));

/// Whether [a] and [b] are the same, in a time that doesn't tell where they
/// begin to differ.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var differs = 0;
  for (var i = 0; i < a.length; i++) {
    differs |= a[i] ^ b[i];
  }
  return differs == 0;
}

/// [length] bytes that nobody can guess, unless a test hands in its own
/// [random].
Uint8List randomBytes(int length, {Random? random}) {
  final chance = random ?? Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) chance.nextInt(256),
  ]);
}
