import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:pointycastle/export.dart'
    show
        AEADParameters,
        ChaCha20Poly1305,
        ChaCha7539Engine,
        KeyParameter,
        Poly1305;

/// Something sealed that can't be opened: by another key, for another purpose,
/// cut short, or changed on the way. Says nothing of what it was.
base class SealBroken implements Exception {
  /// A seal that is broken.
  const SealBroken();

  @override
  String toString() => 'SealBroken';
}

/// Something that was sealed in a way that only a newer app knows.
final class SealNewer extends SealBroken {
  /// A seal of a later format.
  const SealNewer();

  @override
  String toString() => 'SealNewer';
}

/// 32 bytes that seal and open.
///
/// Sealed is base64url without padding of `1 | nonce (12, random) |
/// ChaCha20-Poly1305 (RFC 8439) of the text, 0x80 and as many zeros as fill
/// steps of 64 | tag (16)`. The first byte is the format's number. The zeros
/// keep a server from telling a title or a name by its length. What a piece
/// belongs to is bound to it, so that a server can't pass one off as another.
///
/// Its [bytes] stand in no log, no place, no semantics id and no error. Neither
/// does [toString] have them.
@immutable
final class SealKey {
  /// The key of [bytes], which are 32.
  SealKey.of(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (bytes.length != _length) {
      throw ArgumentError('a key has $_length bytes, not ${bytes.length}');
    }
  }

  /// A new key from the system's random numbers.
  factory SealKey.random() => SealKey.of(_random(_length));

  static const int _length = 32;
  static const int _version = 1;
  static const int _nonceLength = 12;
  static const int _tagLength = 16;
  static const int _step = 64;

  /// The key itself.
  final Uint8List bytes;

  /// The key for one [purpose] alone: who knows it can't tell this one.
  SealKey derive(String purpose) => SealKey.of(_expand('key', purpose, 32));

  /// What a server may call this key by, for one [purpose]: 32 hex letters that
  /// tell nothing about it.
  String idFor(String purpose) => [
    for (final byte in _expand('id', purpose, 16))
      byte.toRadixString(16).padLeft(2, '0'),
  ].join();

  /// HKDF-SHA256 (RFC 5869) of this key, for one [kind] of thing and [purpose].
  List<int> _expand(String kind, String purpose, int length) {
    final prk = Hmac(sha256, ascii.encode('skystream seal v1')).convert(bytes);
    // One block is enough for 32 bytes.
    return Hmac(
      sha256,
      prk.bytes,
    ).convert([...utf8.encode('$kind|$purpose'), 1]).bytes.sublist(0, length);
  }

  /// Seals [clear] as something that belongs to [of].
  String seal(List<int> clear, {required String of}) {
    final nonce = _random(_nonceLength);
    final sealed = _run(
      isSealing: true,
      nonce: nonce,
      of: of,
      input: Uint8List((clear.length ~/ _step + 1) * _step)
        ..setAll(0, clear)
        ..[clear.length] = 0x80,
    );
    final all = BytesBuilder(copy: false)
      ..addByte(_version)
      ..add(nonce)
      ..add(sealed);
    return base64Url.encode(all.takeBytes()).replaceAll('=', '');
  }

  /// What was [sealed] as something that belongs to [of]. Throws [SealBroken],
  /// and [SealNewer] for what a newer app has sealed.
  Uint8List open(String sealed, {required String of}) {
    final Uint8List all;
    try {
      all = base64Url.decode(base64Url.normalize(sealed));
    } on FormatException {
      throw const SealBroken();
    }
    const start = 1 + _nonceLength;
    if (all.isNotEmpty && all.first > _version) throw const SealNewer();
    if (all.length < start + _tagLength || all.first != _version) {
      throw const SealBroken();
    }
    final text = _run(
      isSealing: false,
      nonce: Uint8List.sublistView(all, 1, start),
      of: of,
      input: Uint8List.sublistView(all, start),
    );
    var end = text.length - 1;
    while (end >= 0 && text[end] == 0) {
      end--;
    }
    if (end < 0 || text[end] != 0x80) throw const SealBroken();
    return Uint8List.sublistView(text, 0, end);
  }

  Uint8List _run({
    required bool isSealing,
    required Uint8List nonce,
    required String of,
    required Uint8List input,
  }) {
    final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
      ..init(
        isSealing,
        AEADParameters(
          KeyParameter(bytes),
          _tagLength * 8,
          nonce,
          utf8.encode('$_version|$of'),
        ),
      );
    final out = Uint8List(cipher.getOutputSize(input.length));
    try {
      var length = cipher.processBytes(input, 0, input.length, out, 0);
      length += cipher.doFinal(out, length);
      return Uint8List.sublistView(out, 0, length);
    } on Object {
      // Its tag is wrong. The package throws several kinds, and Errors too.
      if (isSealing) rethrow;
      throw const SealBroken();
    }
  }

  @override
  bool operator ==(Object other) {
    if (other is! SealKey) return false;
    var difference = 0;
    for (var i = 0; i < _length; i++) {
      difference |= bytes[i] ^ other.bytes[i];
    }
    return difference == 0;
  }

  @override
  int get hashCode => Object.hashAll(bytes);

  @override
  String toString() => 'SealKey';
}

Uint8List _random(int length) {
  final random = Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}
