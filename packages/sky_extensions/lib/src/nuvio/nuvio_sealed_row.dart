/// How a Nuvio scraper's row holds its settings, with the passwords among them
/// encrypted (6G-R1): the stored form and its cipher. Where the key lies, and
/// what becomes of a scraper without it, is `NuvioSettingsVault`'s to know.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// What the text of a row with an encrypted value starts with. No row without
/// one does: v2 wrote an object, and so does this app.
const String kNuvioSealedMark = '["sealed",';

/// The settings of one scraper as its row holds them.
///
/// **Without an encrypted value** the row is the JSON object it always was.
/// **With one** it is a list: `["sealed", 1, {the settings}, [the names of those
/// that are encrypted]]`. The names stand beside the values, so nothing in a
/// value says that it is encrypted, and a password that looks like the stored
/// form is a password. The settings keep their order, so what is opened again
/// is, to the letter, what was there before.
final class NuvioRow {
  const NuvioRow._(this.fields, this.sealed, [this.fault]);

  /// The row that [text] is; empty for none, and for what no version wrote.
  factory NuvioRow.parse(String? text) {
    if (text == null || text.isEmpty) return none;
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      // Cut short, say.
    }
    if (json is Map<String, Object?>) return NuvioRow._(json, const {});
    if (!text.startsWith(kNuvioSealedMark)) return none;
    return switch (json) {
      [
        _,
        _version,
        final Map<String, Object?> fields,
        final List<Object?> names,
      ] =>
        NuvioRow._(fields, {...names.whereType<String>()}),
      [_, final int version, ...] when version > _version => const NuvioRow._(
        {},
        {},
        NuvioRowFault.newer,
      ),
      _ => const NuvioRow._({}, {}, NuvioRowFault.damaged),
    };
  }

  /// The row of a scraper with nothing saved.
  static const NuvioRow none = NuvioRow._({}, {});

  /// The number of the stored form, for a later one to be told from it.
  static const int _version = 1;

  /// The settings, in their order. An encrypted one's value is a text that
  /// [NuvioValueKey.open] reads.
  final Map<String, Object?> fields;

  /// The names of the encrypted ones.
  final Set<String> sealed;

  /// Why nothing of a row with encrypted values can be read, whatever the key.
  final NuvioRowFault? fault;

  /// The text to store. It throws what `jsonEncode` does for a value that is no
  /// JSON.
  String get text => jsonEncode(
    sealed.isEmpty
        ? fields
        : [
            'sealed',
            _version,
            fields,
            [...sealed],
          ],
  );

  /// These settings, with those of [before] that [names] has as they lie
  /// there: in the order of [before], and what is new behind it.
  NuvioRow keeping(Set<String> names, {required NuvioRow before}) {
    if (names.isEmpty) return this;
    return NuvioRow._({
      for (final MapEntry(key: name, :value) in before.fields.entries)
        if (names.contains(name))
          name: value
        else if (fields.containsKey(name))
          name: fields[name],
      ...fields,
    }, names.intersection(before.sealed));
  }

  /// This row with the settings [names] of the scraper [scraperId] encrypted
  /// with [key], for the row that it has in the repository [slug], or for the one
  /// that several share. Those that are already stay as they lie.
  NuvioRow sealing(
    Iterable<String> names,
    NuvioValueKey key, {
    required String scraperId,
    String? slug,
  }) {
    final open = names.toSet().difference(sealed);
    return NuvioRow._(
      {
        for (final MapEntry(key: name, :value) in fields.entries)
          name: open.contains(name)
              ? key.seal(value, slug: slug, scraperId: scraperId, field: name)
              : value,
      },
      {
        // In the order of the settings.
        for (final name in fields.keys)
          if (sealed.contains(name) || open.contains(name)) name,
      },
    );
  }

  /// The settings of the scraper [scraperId], those that [key] opens among them,
  /// and the names of those that it doesn't, which are left out. [slug] is as
  /// [sealing] had it.
  ({Map<String, Object?> values, Set<String> unread}) opened(
    NuvioValueKey? key, {
    required String scraperId,
    String? slug,
  }) {
    final values = <String, Object?>{};
    final unread = {...sealed};
    for (final MapEntry(key: name, :value) in fields.entries) {
      if (!sealed.contains(name)) {
        values[name] = value;
        continue;
      }
      final plain = value is String
          ? key?.open(value, slug: slug, scraperId: scraperId, field: name)
          : null;
      if (plain == null) continue;
      values[name] = plain;
      unread.remove(name);
    }
    return (values: values, unread: unread);
  }

  /// Nothing of what it holds.
  @override
  String toString() => 'NuvioRow(${fields.length}, ${sealed.length} encrypted)';
}

/// Why a row that holds encrypted values can't be read at all.
enum NuvioRowFault {
  /// A later version of the app wrote it, in a form of its own.
  newer,

  /// It isn't whole.
  damaged,
}

/// The key that the encrypted values of every scraper's row are read with, and
/// the cipher: AES-256-GCM, with a new random nonce for each value.
final class NuvioValueKey {
  NuvioValueKey._(this._bytes);

  /// A new key.
  factory NuvioValueKey.make() => NuvioValueKey._(_random(_length));

  static const int _length = 32;
  static const int _nonceLength = 12;
  static const int _tagBits = 128;

  /// The key that [text] is ([stored]), or null for any other text.
  static NuvioValueKey? parse(String text) {
    try {
      final bytes = base64.decode(text);
      return bytes.length == _length ? NuvioValueKey._(bytes) : null;
    } on FormatException {
      return null;
    }
  }

  final Uint8List _bytes;

  /// The text to keep it as.
  String get stored => base64.encode(_bytes);

  /// [value], any JSON value but null, as a text that only this key reads, and
  /// only as the setting [field] of [scraperId]: of the one in the repository
  /// [slug], or without it of the row that several share.
  String seal(
    Object? value, {
    required String scraperId,
    required String field,
    String? slug,
  }) {
    final nonce = _random(_nonceLength);
    final plain = utf8.encode(jsonEncode(value));
    final sealed = _cipher(
      true,
      nonce,
      _bound(slug, scraperId, field),
    ).process(plain);
    return base64.encode([...nonce, ...sealed]);
  }

  /// The value that [seal] made [sealed] of, or null when it was made with
  /// another key, for another setting, another scraper or another repository's,
  /// or is damaged.
  Object? open(
    String sealed, {
    required String scraperId,
    required String field,
    String? slug,
  }) {
    try {
      final bytes = base64.decode(sealed);
      final nonce = Uint8List.sublistView(bytes, 0, _nonceLength);
      final plain = _cipher(
        false,
        nonce,
        _bound(slug, scraperId, field),
      ).process(Uint8List.sublistView(bytes, _nonceLength));
      return jsonDecode(utf8.decode(plain));
    } on Object {
      // No Base64, too short, or a tag that doesn't fit. Which one is nobody's
      // business: an error of these can quote what it read.
      return null;
    }
  }

  /// What a value is bound to. As JSON, so that no two of them are written alike:
  /// a list with a slug is longer than any without.
  static Uint8List _bound(String? slug, String scraperId, String field) =>
      utf8.encode(jsonEncode(['nuvio', ?slug, scraperId, field]));

  GCMBlockCipher _cipher(bool sealing, Uint8List nonce, Uint8List bound) =>
      GCMBlockCipher(AESEngine())..init(
        sealing,
        AEADParameters(KeyParameter(_bytes), _tagBits, nonce, bound),
      );

  static final Random _source = Random.secure();

  static Uint8List _random(int length) => Uint8List.fromList([
    for (var i = 0; i < length; i++) _source.nextInt(256),
  ]);

  /// Nothing of the key.
  @override
  String toString() => 'NuvioValueKey';
}
