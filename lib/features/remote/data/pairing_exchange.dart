/// The pairing of a phone with a TV or a computer: two devices that know the same
/// six digits agree on a key that nobody can work out who has only listened.
///
/// It is SPAKE2 as RFC 9382 has it, with P-256, SHA-256, HKDF and HMAC; the
/// phone is its A, the TV or computer its B. A key made of the digits alone
/// would be found out at home in a second: a million tries. Here a stranger
/// has one guess for each pairing begun with the device itself, and the device
/// counts them (`RemoteHost`).
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:pointycastle/export.dart';

final ECDomainParameters _p256 = ECCurve_secp256r1();

/// The prime of its field.
final BigInt _p = BigInt.parse(
  'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
  radix: 16,
);

/// The RFC's two points for P-256 (its section 6).
final ECPoint _m = _p256.curve.decodePoint(
  _hex('02886e2f97ace46e55ba9dd7242579f2993b64e16ef3dcab95afd497333d8fa12f'),
)!;
final ECPoint _n = _p256.curve.decodePoint(
  _hex('03d8bbd6c639c62937b04d997f38c3770719c629d7014d49a24b4f98baa1292b49'),
)!;

/// What the digits come to. It takes the longest of the exchange, and how long
/// may tell something of the digits: so it is made ahead, before the other
/// device can wait for it.
final class PairingSecret {
  PairingSecret._(this._w) : _forPhone = (_m * _w)!, _forHost = (_n * _w)!;

  /// Of the digits [code] that the device [hostId] shows.
  factory PairingSecret.of(String code, {required String hostId}) {
    final hash = _sha512(
      utf8.encode('skystream remote\u0000$hostId\u0000$code'),
    );
    final w = _toInt(hash) % _p256.n;
    // One in 2^256; there is no point to it then.
    return PairingSecret._(w == BigInt.zero ? BigInt.one : w);
  }

  @visibleForTesting
  PairingSecret.ofNumber(BigInt w) : this._(w);

  final BigInt _w;
  final ECPoint _forPhone;
  final ECPoint _forHost;

  /// Nothing of the digits.
  @override
  String toString() => 'PairingSecret';
}

/// One side of one pairing: a new one for each try.
final class PairingExchange {
  PairingExchange({
    required PairingSecret secret,
    required bool isPhone,
    required String phoneId,
    required String hostId,
    @visibleForTesting BigInt? scalar,
  }) : _secret = secret,
       _isPhone = isPhone,
       _phoneId = phoneId,
       _hostId = hostId,
       _scalar = scalar ?? _randomScalar() {
    final mask = isPhone ? secret._forPhone : secret._forHost;
    point = ((_p256.G * _scalar)! + mask)!.getEncoded(false);
  }

  final PairingSecret _secret;
  final bool _isPhone;
  final String _phoneId;
  final String _hostId;
  final BigInt _scalar;

  /// What the other side is sent.
  late final Uint8List point;

  /// What both know once the other side has sent [theirs]; null where that is no
  /// point of the curve. Whether the digits were the same shows only in the
  /// confirmations.
  PairingAgreement? agree(List<int> theirs) {
    final peer = _pointOf(theirs);
    if (peer == null) return null;
    final mask = _isPhone ? _secret._forHost : _secret._forPhone;
    final bare = (peer - mask)!;
    if (bare.isInfinity) return null;
    // P-256 has no small subgroups: the RFC's h is 1.
    final shared = (bare * _scalar)!;
    final own = point;
    final other = Uint8List.fromList(theirs);
    final transcript = BytesBuilder(copy: false);
    for (final part in [
      utf8.encode(_phoneId),
      utf8.encode(_hostId),
      if (_isPhone) ...[own, other] else ...[other, own],
      shared.getEncoded(false),
      _toBytes(_secret._w),
    ]) {
      transcript
        ..add(_lengthOf(part))
        ..add(part);
    }
    final all = transcript.takeBytes();
    final hash = SHA256Digest().process(all);
    final confirming = hkdf(
      Uint8List.sublistView(hash, 16),
      info: 'ConfirmationKeys',
      length: 32,
    );
    final ofPhone = hmac(Uint8List.sublistView(confirming, 0, 16), all);
    final ofHost = hmac(Uint8List.sublistView(confirming, 16), all);
    return PairingAgreement._(
      own: _isPhone ? ofPhone : ofHost,
      theirs: _isPhone ? ofHost : ofPhone,
      key: Uint8List.sublistView(hash, 0, 16),
    );
  }

  /// The point [encoded] names: 65 bytes, not compressed, and on the curve,
  /// which pointycastle doesn't look at. A point beside the curve would give
  /// the scalar away.
  static ECPoint? _pointOf(List<int> encoded) {
    if (encoded.length != 65 || encoded[0] != 4) return null;
    final curve = _p256.curve;
    final x = _toInt(encoded.sublist(1, 33));
    final y = _toInt(encoded.sublist(33));
    if (x >= _p || y >= _p) return null;
    final a = curve.a!.toBigInteger()!;
    final b = curve.b!.toBigInteger()!;
    if ((y * y - (x * x * x + a * x + b)) % _p != BigInt.zero) return null;
    return curve.createPoint(x, y);
  }

  static BigInt _randomScalar() {
    while (true) {
      final value = _toInt(randomBytes(32));
      if (value > BigInt.zero && value < _p256.n) return value;
    }
  }

  @override
  String toString() => 'PairingExchange';
}

/// What the two sides know after [PairingExchange.agree].
final class PairingAgreement {
  const PairingAgreement._({
    required this.own,
    required Uint8List theirs,
    required this.key,
  }) : _theirs = theirs;

  /// This side's proof that it has the key.
  final Uint8List own;
  final Uint8List _theirs;

  /// The key both have, once [isConfirmedBy] has said so.
  final Uint8List key;

  /// Whether [proof] shows that the other side has the same key, so had the
  /// same digits.
  bool isConfirmedBy(List<int> proof) => sameBytes(proof, _theirs);

  @override
  String toString() => 'PairingAgreement';
}

/// [length] random bytes from the system's own source.
Uint8List randomBytes(int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) _source.nextInt(256)]);

final Random _source = Random.secure();

/// Whether [a] and [b] are the same, in a time that doesn't say where they part.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

/// HMAC-SHA-256 of [message] under [key].
Uint8List hmac(Uint8List key, Uint8List message) =>
    (HMac(SHA256Digest(), 64)..init(KeyParameter(key))).process(message);

/// HKDF-SHA-256 (RFC 5869).
Uint8List hkdf(
  Uint8List key, {
  required String info,
  required int length,
  Uint8List? salt,
}) =>
    (HKDFKeyDerivator(SHA256Digest())
          ..init(HkdfParameters(key, length, salt, utf8.encode(info))))
        .process(Uint8List(0));

Uint8List _sha512(Uint8List message) => SHA512Digest().process(message);

/// A length as the RFC writes it: eight bytes, the smallest first.
Uint8List _lengthOf(List<int> part) =>
    Uint8List(8)..buffer.asByteData().setUint32(0, part.length, Endian.little);

BigInt _toInt(List<int> bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

/// 32 bytes, the highest first.
Uint8List _toBytes(BigInt value) {
  final bytes = Uint8List(32);
  var rest = value;
  for (var i = 31; i >= 0; i--) {
    bytes[i] = (rest & BigInt.from(0xff)).toInt();
    rest >>= 8;
  }
  return bytes;
}

Uint8List _hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);
