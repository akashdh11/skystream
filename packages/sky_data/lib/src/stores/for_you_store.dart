import 'dart:convert';

import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_net/sky_net.dart' show CachedResponse;

import '../db/app_database.dart';
import '../models/for_you.dart';
import 'drift_http_cache_store.dart';

/// The key of the one row, which no request has: theirs begin with `GET`.
const String kForYouRow = 'for-you';

/// How long a list is worth showing. It is reckoned anew every day, but for
/// somebody who is offline for longer.
const Duration kForYouKept = Duration(days: 30);

const int _version = 1;

/// Keeps what a profile was last suggested ("For you", batch 2, part E), in the
/// table of the web's answers in the profile's own database: it can be fetched
/// again like them, so it goes with "Clear cache", with Reset Data and with the
/// profile, and into no backup and no sync.
final class ForYouStore {
  ForYouStore(AppDatabase db) : _rows = DriftHttpCacheStore(db);

  final DriftHttpCacheStore _rows;

  /// The list, or null when there is none, it is past [kForYouKept], or it can't
  /// be read.
  Future<ForYouList?> read({required DateTime now}) async {
    final row = await _rows.read(kForYouRow);
    if (row == null || now.isAfter(row.expiresAt)) return null;
    try {
      return _listOf(jsonDecode(utf8.decode(row.body)));
    } on FormatException {
      return null;
    }
  }

  Future<void> write(ForYouList list) => _rows.write(
    kForYouRow,
    CachedResponse(
      statusCode: 200,
      headers: const {},
      body: utf8.encode(jsonEncode(_jsonOf(list))),
      storedAt: list.reckonedAt,
      expiresAt: list.reckonedAt.add(kForYouKept),
    ),
  );

  /// How many bytes the list takes, in a database that holds no other answers:
  /// the first profile's are counted with the web's.
  Future<int> totalBytes() => _rows.totalBytes();

  /// Deletes the list, in a database that holds no other answers.
  Future<void> clear() => _rows.clear();
}

Map<String, Object?> _jsonOf(ForYouList list) => {
  'version': _version,
  'at': list.reckonedAt.millisecondsSinceEpoch,
  'seeds': [...list.seeds],
  'history': list.fromHistory,
  'titles': [
    for (final title in list.titles)
      {
        'kind': title.kind.name,
        'id': title.id,
        'name': title.name,
        'poster': title.posterUrl,
        'year': ?title.year,
      },
  ],
};

ForYouList? _listOf(Object? json) => switch (json) {
  {
    'version': _version,
    'at': final int at,
    'seeds': final List<Object?> seeds,
    'titles': final List<Object?> titles,
  } =>
    ForYouList(
      reckonedAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
      seeds: Set.unmodifiable(seeds.whereType<String>()),
      fromHistory: json['history'] == true,
      titles: List.unmodifiable([for (final title in titles) ?_titleOf(title)]),
    ),
  _ => null,
};

ForYouTitle? _titleOf(Object? json) => switch (json) {
  {
    'kind': final String kind,
    'id': final int id,
    'name': final String name,
    'poster': final String poster,
  } =>
    switch (TmdbKind.values.asNameMap()[kind]) {
      null => null,
      final kind => ForYouTitle(
        kind: kind,
        id: id,
        name: name,
        posterUrl: poster,
        year: switch (json['year']) {
          final int year => year,
          _ => null,
        },
      ),
    },
  _ => null,
};
