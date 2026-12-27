import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:sky_net/sky_net.dart' show CachedResponse;

import '../db/app_database.dart';
import 'drift_http_cache_store.dart';

/// The key of the one row, which no request has: theirs begin with `GET`.
const String kListedTitlesRow = 'listed-titles';

/// How many titles are kept. The one that was played longest ago goes first.
const int kListedTitlesMax = 200;

/// How long the row is kept after the last play that wrote it.
const Duration kListedTitlesKept = Duration(days: 365);

/// The mark under which [ListedTitlesStore] keeps [text], a title's identity or
/// its address.
String listedMarkOf(String text) =>
    sha256.convert(utf8.encode(text)).toString().substring(0, 16);

/// Keeps which title of the history a listing means, where a plugin's details
/// give it another address than its listing does: two marks for each, and
/// neither an address nor a name.
///
/// They tell of what somebody has watched all the same, for whoever has the
/// plugin's listing can reckon the marks of its titles. So each goes with its
/// title's row in the history ([titlesGone]).
///
/// It lies in the table of the web's answers in the profile's own database, as
/// `ForYouStore` does: nothing is lost with it but a word on Home, so it goes
/// with "Clear cache", with Reset Data and with the profile, and into no backup
/// and no sync.
final class ListedTitlesStore {
  ListedTitlesStore(AppDatabase db) : _db = db, _rows = DriftHttpCacheStore(db);

  final AppDatabase _db;
  final DriftHttpCacheStore _rows;

  /// The mark of each title's address in the history, by the mark of what its
  /// listing shows, the last one played last. Empty when nothing is kept, or it
  /// can't be read.
  Future<Map<String, String>> read({required DateTime now}) async {
    final row = await _rows.read(kListedTitlesRow);
    if (row == null || now.isAfter(row.expiresAt)) return const {};
    return _titlesOf(row);
  }

  /// Keeps that the title [listed], by its identity, is at [address] in the
  /// history, and returns what is kept now. What was taken out meanwhile stays
  /// out: it goes by what is there, not by what somebody has read before.
  Future<Map<String, String>> note(
    String listed,
    String address, {
    required DateTime now,
  }) => _db.transaction(() async {
    final mark = listedMarkOf(listed);
    // At the end, as the last one played.
    final titles = {...await read(now: now)}..remove(mark);
    titles[mark] = listedMarkOf(address);
    while (titles.length > kListedTitlesMax) {
      titles.remove(titles.keys.first);
    }
    await _write(titles, expiresAt: now.add(kListedTitlesKept));
    return Map.unmodifiable(titles);
  });

  /// The history has no row of the titles at [addresses] any more, or, with
  /// null, none at all.
  Future<void> titlesGone(Iterable<String>? addresses) =>
      _db.transaction(() async {
        final row = await _rows.read(kListedTitlesRow);
        if (row == null) return;
        final gone = {...?addresses?.map(listedMarkOf)};
        await _write({
          if (addresses != null)
            for (final MapEntry(:key, :value) in _titlesOf(row).entries)
              if (!gone.contains(value)) key: value,
        }, expiresAt: row.expiresAt);
      });

  Future<void> _write(
    Map<String, String> titles, {
    required DateTime expiresAt,
  }) async {
    if (titles.isEmpty) {
      await (_db.delete(
        _db.httpCacheEntries,
      )..where((t) => t.key.equals(kListedTitlesRow))).go();
      return;
    }
    await _rows.write(
      kListedTitlesRow,
      CachedResponse(
        statusCode: 200,
        headers: const {},
        body: utf8.encode(jsonEncode(titles)),
        // So that a prune, which keeps the newest, never takes it for an old
        // answer of the web's.
        storedAt: expiresAt,
        expiresAt: expiresAt,
      ),
    );
  }

  static Map<String, String> _titlesOf(CachedResponse row) {
    try {
      return switch (jsonDecode(utf8.decode(row.body))) {
        final Map<String, Object?> json => Map.unmodifiable({
          for (final MapEntry(:key, :value) in json.entries)
            if (value is String) key: value,
        }),
        _ => const {},
      };
    } on FormatException {
      return const {};
    }
  }
}
