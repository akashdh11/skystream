/// How a phone and the device it steers begin: they pair, once, by the digits on
/// the device's screen, and from then on open a [SealedLine] by the key they
/// both kept.
///
/// The phone speaks first, each message a frame of JSON in the clear. To pair:
///
///     phone  {v: 1, want: pair, id, point}
///     host   {point}                          or {no: closed | busy}
///     phone  {proof}
///     host   {proof}                          or {no: digits | closed}
///
/// To open a line, straight after that or any time later:
///
///     phone  {v: 1, want: line, id, nonce}
///     host   {nonce, proof}                   or {no: unknown}
///     phone  {proof}
///     host   {in: true}, sealed               or {no: busy}, sealed
///
/// Only with that last word does the line stand for the phone: until then the
/// device takes no more than the opening's short frames, and may have no place.
///
/// Before that, a phone that has only an address may ask whose it is:
///
///     phone  {v: 1, want: who}
///     host   {id, name}
///
/// The phone proves first that it had the digits: a stranger learns nothing
/// from the host without having spent a try. A `no: version` answers a phone
/// of another version.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:skystream/features/remote/data/pairing_exchange.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show nameOf;

const int kRemoteVersion = 1;

/// How long either side waits for the other's next word in the opening, at most.
const Duration kOpeningWait = Duration(seconds: 10);

/// How long a device waits for a stranger's first word, and for the proof of one
/// that pairs: the phone says both by itself, and who only holds a place, or the
/// digits, has to give them back soon.
const Duration kFirstWordWait = Duration(seconds: 3);
const Duration kProofWait = Duration(seconds: 5);

/// Why a phone wasn't let in.
enum RemoteRefusal {
  /// The digits were others.
  digits,

  /// The device shows no digits now, or this phone has had all of its tries with
  /// them: its page has to be opened again.
  closed,

  /// This address is pairing already, or too many are connected.
  busy,

  /// The device doesn't know this phone, or no longer.
  unknown,

  /// One of the two has another version of the app.
  version,

  /// It doesn't answer, or not as this app would.
  unreachable;

  static RemoteRefusal _of(Map<String, Object?>? answer) =>
      values.asNameMap()[answer?['no']] ?? unreachable;
}

/// Asks over [wire] whose device this is; null where it is none of this app's.
Future<({String id, String? name})?> askWho(RemoteWire wire) async {
  wire.sendOpen({'v': kRemoteVersion, 'want': 'who'});
  final answer = await wire.nextOpen(within: kOpeningWait);
  return switch (answer?['id']) {
    final String id when id.isNotEmpty && id.length <= 64 => (
      id: id,
      name: nameOf(answer?['name']),
    ),
    _ => null,
  };
}

/// What the phone [phoneId] needs to pair with [hostId] by the [digits] on its
/// screen. It is made before the device is called: it takes the longest of it
/// all, and how long may tell something of the digits.
PairingExchange pairingWith(
  String hostId, {
  required String phoneId,
  required String digits,
}) => PairingExchange(
  secret: PairingSecret.of(digits, hostId: hostId),
  isPhone: true,
  phoneId: phoneId,
  hostId: hostId,
);

/// Pairs over [wire] as the phone [phoneId], by [exchange] ([pairingWith]); the
/// key to keep, or why not.
Future<(Uint8List?, RemoteRefusal?)> pairAsPhone(
  RemoteWire wire,
  PairingExchange exchange, {
  required String phoneId,
}) async {
  wire.sendOpen({
    'v': kRemoteVersion,
    'want': 'pair',
    'id': phoneId,
    'point': base64Encode(exchange.point),
  });
  final first = await wire.nextOpen(within: kOpeningWait);
  final point = bytesOf(first?['point']);
  if (point == null) return (null, RemoteRefusal._of(first));
  final agreed = exchange.agree(point);
  if (agreed == null) return (null, RemoteRefusal.unreachable);
  wire.sendOpen({'proof': base64Encode(agreed.own)});
  final second = await wire.nextOpen(within: kOpeningWait);
  final proof = bytesOf(second?['proof']);
  if (proof == null) return (null, RemoteRefusal._of(second));
  // Somebody who stands in the device's place and hasn't got its digits.
  if (!agreed.isConfirmedBy(proof)) return (null, RemoteRefusal.digits);
  return (keyToKeep(agreed.key), null);
}

/// Opens a line over [wire] as the phone [phoneId], by the [key] of the
/// pairing; the line, or why not.
Future<(SealedLine?, RemoteRefusal?)> openAsPhone(
  RemoteWire wire, {
  required String phoneId,
  required String hostId,
  required Uint8List key,
}) async {
  final own = randomBytes(kNonceLength);
  wire.sendOpen({
    'v': kRemoteVersion,
    'want': 'line',
    'id': phoneId,
    'nonce': base64Encode(own),
  });
  final answer = await wire.nextOpen(within: kOpeningWait);
  final theirs = bytesOf(answer?['nonce']);
  final proof = bytesOf(answer?['proof']);
  if (theirs == null || theirs.length != kNonceLength || proof == null) {
    return (null, RemoteRefusal._of(answer));
  }
  final proofs = LineProofs(
    key: key,
    phoneId: phoneId,
    hostId: hostId,
    phoneNonce: own,
    hostNonce: theirs,
  );
  if (!sameBytes(proof, proofs.ofHost)) return (null, RemoteRefusal.unknown);
  wire.sendOpen({'proof': base64Encode(proofs.ofPhone)});
  final line = SealedLine(
    wire: wire,
    key: key,
    phoneNonce: own,
    hostNonce: theirs,
    isPhone: true,
  );
  final word = await line.next(within: kOpeningWait);
  return word?['in'] == true ? (line, null) : (null, RemoteRefusal._of(word));
}

const int kNonceLength = 16;

/// The key both sides keep, from the one that a pairing gave them.
Uint8List keyToKeep(Uint8List agreed) =>
    hkdf(agreed, info: 'skystream remote pairing', length: 32);

/// What each side shows the other to prove that it has the key, for this one
/// connection.
final class LineProofs {
  LineProofs({
    required Uint8List key,
    required String phoneId,
    required String hostId,
    required Uint8List phoneNonce,
    required Uint8List hostNonce,
  }) : ofPhone = _proof('phone', key, phoneId, hostId, phoneNonce, hostNonce),
       ofHost = _proof('host', key, phoneId, hostId, phoneNonce, hostNonce);

  final Uint8List ofPhone;
  final Uint8List ofHost;

  static Uint8List _proof(
    String side,
    Uint8List key,
    String phoneId,
    String hostId,
    Uint8List phoneNonce,
    Uint8List hostNonce,
  ) => hmac(
    key,
    // As JSON, so that no two of them are written alike.
    utf8.encode(
      jsonEncode([
        'skystream remote',
        kRemoteVersion,
        side,
        phoneId,
        hostId,
        base64Encode(phoneNonce),
        base64Encode(hostNonce),
      ]),
    ),
  );
}

/// The bytes that [value] writes in Base64, or null.
Uint8List? bytesOf(Object? value) {
  if (value is! String) return null;
  try {
    return base64Decode(value);
  } on FormatException {
    return null;
  }
}
