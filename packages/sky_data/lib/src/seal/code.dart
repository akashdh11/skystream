import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// The letters of a code: none that is taken for another, so no I, O, 0 and 1.
const String kCodeLetters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// How many letters the code of a watch party has.
const int kPartyCodeLetters = 8;

/// How many letters the short code has that lets a second device into the sync.
const int kDeviceCodeLetters = 12;

/// A new code of [letters] letters, from the system's random numbers.
///
/// The device alone makes it: a server only ever sees an id made from its key.
String newCode(int letters) {
  final random = Random.secure();
  return [
    for (var i = 0; i < letters; i++)
      kCodeLetters[random.nextInt(kCodeLetters.length)],
  ].join();
}

final RegExp _between = RegExp(r'[\s\p{Pd}_.]+', unicode: true);

/// The code of [letters] letters that somebody typed or scanned, in whatever
/// case and with whatever spaces and dashes. Null when it can't be one.
String? readCode(String typed, int letters) {
  final code = typed.replaceAll(_between, '').toUpperCase();
  if (code.length != letters) return null;
  return code.split('').every(kCodeLetters.contains) ? code : null;
}

/// [code] as it is shown, in fours: "K7QM 4TXA".
String showCode(String code) => [
  for (var i = 0; i < code.length; i += 4)
    code.substring(i, min(i + 4, code.length)),
].join(' ');

/// What the others in a watch party know a member by who comes in with [secret],
/// as `server/src/party.js` makes it. A member knows its own before it comes in,
/// so that what it seals can be bound to it.
String partyIdOf(String secret) => base64Url
    .encode(sha256.convert(utf8.encode('member|$secret')).bytes)
    .substring(0, 16);
