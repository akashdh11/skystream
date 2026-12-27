import 'dart:convert';

import 'package:meta/meta.dart';

import '../seal/seal_key.dart';

/// The secret that a person's devices share, and what comes of it: the name the
/// server knows the space by, the word that lets a device write there, and the
/// key that nobody but the devices has.
///
/// The secret is kept in the secure store alone. It stands in no log, no place
/// and no error, and neither does [toString] have it.
@immutable
final class SyncSpace {
  SyncSpace._(this._secret);

  /// A new space, which the server doesn't know yet.
  factory SyncSpace.fresh() => SyncSpace._(SealKey.random());

  /// The space whose [toSecret] is [text]; null for what can't be one.
  static SyncSpace? fromSecret(String text) {
    try {
      final bytes = base64Url.decode(base64Url.normalize(text));
      return bytes.length == 32 ? SyncSpace._(SealKey.of(bytes)) : null;
    } on FormatException {
      return null;
    }
  }

  final SealKey _secret;

  /// What the server knows it by.
  late final String id = _secret.idFor('sync space');

  /// What a device shows the server to read and write there.
  late final String token = _text(_secret.derive('sync token'));

  /// What seals all that goes there.
  late final SealKey key = _secret.derive('sync');

  /// The secret as text: for the secure store, and sealed for a second device.
  String toSecret() => _text(_secret);

  static String _text(SealKey key) =>
      base64Url.encode(key.bytes).replaceAll('=', '');

  @override
  String toString() => 'SyncSpace';
}
