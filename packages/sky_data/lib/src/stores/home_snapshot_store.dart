import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../db/app_database.dart';
import '../models/home_snapshot.dart';
import 'download_record_store.dart' show RunInWorker;
import 'store_support.dart';

/// The most providers whose snapshot the store keeps.
const int kHomeSnapshotMax = 4;

/// The most bytes of stored body a snapshot keeps: 256 KiB, gzipped.
const int kHomeSnapshotMaxBytes = 262144;

/// The encoding of the body this build writes, and the only one it reads.
const int kHomeSnapshotVersion = 1;

/// The homes Home showed, kept so that the next start shows one before its
/// provider answers again (plan 3D, Ruling 3D-5): one row per provider in
/// `HomeSnapshots`, at most [kHomeSnapshotMax] of them.
///
/// **The body.** A snapshot's sections are stored as UTF-8 JSON, gzipped
/// ([encodeHomeSnapshotBody], version [kHomeSnapshotVersion]), at most
/// [kHomeSnapshotMaxBytes] of it. They hold the titles' words and addresses,
/// art addresses among them, and no request header and no target: the
/// provider's id and each title's address make the target again. Encoding a
/// home of 24 sections of 40 titles holds an isolate for about 10 ms, and
/// decoding it about as long, so both run on a worker ([RunInWorker],
/// `Isolate.run` unless a test passes another): one call for each save, and
/// one for each read of a stored body of this version.
///
/// **Past the bound.** A home whose body passes [kHomeSnapshotMaxBytes] keeps
/// its most leading sections whose body fits, the rows a person sees first.
/// They are found inside the save's one worker call, by halving the range of
/// counts still open after the whole was encoded: five encodes at most for 24
/// sections, six with the whole, where dropping one section at a time could
/// take 24. A save leaves out each section with no title first, as reading
/// does, so the sections counted are the ones a read gives back. A home whose
/// first such section alone does not fit is not written, and the provider's
/// stored snapshot is deleted, since it is no longer the provider's home. A
/// home left with no section is not written, and the stored one stays.
///
/// **Four providers.** A save deletes every row beyond the four newest by
/// `savedAtMs`, then by ascending provider id, so of rows tied in time at the
/// boundary the smaller ids stay. The row the save wrote is never among them:
/// it counts as one of the four however old its time, and the oldest of the
/// others goes instead, so a save stamped by a clock that runs behind keeps
/// its snapshot, as `HistoryStore`'s prune keeps the rows a save wrote.
///
/// **Reading.** [read] gives null for a provider with no row. A row of
/// another version, or a body that won't decode or holds no section with a
/// title, reads as none and is deleted, unless the provider's row has changed
/// since it was read: a save that landed meanwhile keeps its snapshot. On
/// reading, a title with no string address or name is left out, and so is a
/// section with no string key or no title left; any other field of the wrong
/// type reads as none.
///
/// **Times.** The store reads no clock: the caller stamps `savedAtMs`.
///
/// **Order of writes.** [save], [delete], [retainPlugins] and [clear] run
/// through one queue, one at a time, in the order they were called, a save's
/// encode with it, so a write called after a save lands after it. Call them outside any
/// transaction of your own: a write waits for the ones before it, and one of
/// those may be waiting for your transaction. Reads are not queued, so await a
/// write before reading what it wrote.
///
/// **No synchronous view**, and so nothing to warm.
class HomeSnapshotStore {
  /// A store over [db]'s `HomeSnapshots`. Each body is encoded and decoded by
  /// [runInWorker], `Isolate.run` unless a test passes another.
  HomeSnapshotStore(AppDatabase db, {this._runInWorker = Isolate.run})
    : _db = db;

  final AppDatabase _db;
  final RunInWorker _runInWorker;

  /// Every write runs through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  // --- Writes ---

  /// Saves [snapshot] as its provider's, replacing the row there was, and
  /// deletes every row beyond the four newest, in one transaction: true. Its
  /// sections with no title are left out first. See the class doc for the
  /// trim past [kHomeSnapshotMaxBytes], and for the two snapshots that write
  /// nothing and answer false.
  Future<bool> save(HomeSnapshot snapshot) {
    return _queue.run(() async {
      final sections = [
        for (final section in snapshot.sections)
          if (section.items.isNotEmpty) section,
      ];
      if (sections.isEmpty) return false;
      final providerId = snapshot.providerId;
      final body = await _fittingBodyOn(_runInWorker, sections);
      if (body == null) {
        await _deleteRow(providerId);
        return false;
      }
      final table = _db.homeSnapshots;
      await _db.transaction(() async {
        await _db
            .into(table)
            .insert(
              HomeSnapshotsCompanion.insert(
                providerId: providerId,
                plugin: snapshot.plugin,
                savedAtMs: snapshot.savedAtMs,
                version: kHomeSnapshotVersion,
                body: body,
              ),
              mode: InsertMode.insertOrReplace,
            );
        await deleteBeyond(
          _db,
          table,
          table.providerId,
          table.savedAtMs,
          (row) => row.providerId,
          kHomeSnapshotMax,
          spare: providerId,
        );
      });
      return true;
    });
  }

  /// Deletes [providerId]'s snapshot, if there is one.
  Future<void> delete(String providerId) =>
      _queue.run(() => _deleteRow(providerId));

  /// Deletes every snapshot whose plugin is not in [plugins]: all of them for
  /// an empty set.
  Future<void> retainPlugins(Set<String> plugins) {
    return _queue.run(() async {
      await (_db.delete(
        _db.homeSnapshots,
      )..where((t) => t.plugin.isNotIn(plugins))).go();
    });
  }

  /// Deletes every snapshot. One saved afterwards is kept: Home may still show
  /// the home it had, and save it again.
  Future<void> clear() => _queue.run(() => _db.delete(_db.homeSnapshots).go());

  // --- Reads ---

  /// [providerId]'s snapshot, or null when it has none. A row of another
  /// version, or a body that won't decode or holds no section with a title,
  /// reads as none and is deleted (see the class doc).
  Future<HomeSnapshot?> read(String providerId) async {
    final row = await (_db.select(
      _db.homeSnapshots,
    )..where((t) => t.providerId.equals(providerId))).getSingleOrNull();
    if (row == null) return null;
    final sections = row.version == kHomeSnapshotVersion
        ? await _sectionsOn(_runInWorker, row.body)
        : null;
    if (sections == null || sections.isEmpty) {
      await _deleteIfUnchanged(row);
      return null;
    }
    return HomeSnapshot(
      providerId: row.providerId,
      plugin: row.plugin,
      savedAtMs: row.savedAtMs,
      sections: sections,
    );
  }

  /// The length in bytes of [providerId]'s stored body, or null when it has
  /// none. The body itself is not read.
  Future<int?> storedBytes(String providerId) async {
    final table = _db.homeSnapshots;
    final bytes = table.body.length;
    final row =
        await (_db.selectOnly(table)
              ..addColumns([bytes])
              ..where(table.providerId.equals(providerId)))
            .getSingleOrNull();
    return row?.read(bytes);
  }

  /// The length in bytes of every stored body together. No body is read.
  Future<int> totalBytes() async {
    final bytes = _db.homeSnapshots.body.length.sum();
    final row = await (_db.selectOnly(
      _db.homeSnapshots,
    )..addColumns([bytes])).getSingle();
    return row.read(bytes) ?? 0;
  }

  // --- Internals ---

  Future<void> _deleteRow(String providerId) async {
    await (_db.delete(
      _db.homeSnapshots,
    )..where((t) => t.providerId.equals(providerId))).go();
  }

  /// Deletes [row], which a read could not use, unless the provider's row is
  /// no longer that one: a save that landed since the read keeps its
  /// snapshot. Not queued, so a read never waits for the writes before it.
  Future<void> _deleteIfUnchanged(HomeSnapshotRow row) async {
    await (_db.delete(_db.homeSnapshots)..where(
          (t) =>
              t.providerId.equals(row.providerId) &
              t.savedAtMs.equals(row.savedAtMs) &
              t.version.equals(row.version) &
              t.body.equals(row.body),
        ))
        .go();
  }
}

/// The body of the most leading [sections] that fits, made by [run] on a
/// worker: one call, however many encodes the trim takes.
///
/// Top-level, as are the functions it sends, so that the closure captures
/// [sections] and nothing else. A closure made inside a method of the store
/// would share its scope with the store's own closures, which hold the
/// database, and that cannot be sent.
Future<Uint8List?> _fittingBodyOn(
  RunInWorker run,
  List<HomeSnapshotSection> sections,
) => run(() => _fittingBody(sections));

/// The sections of the version-1 [body], decoded by [run] on a worker, or
/// null when it won't decode. Top-level for the same reason.
Future<List<HomeSnapshotSection>?> _sectionsOn(
  RunInWorker run,
  Uint8List body,
) => run(() => _sectionsOf(body));

/// The version-1 body of the most leading [sections] whose body fits
/// [kHomeSnapshotMaxBytes], or null when the first alone does not.
///
/// The whole is encoded first. Past the bound, the counts up to `fits` are
/// known to fit and those from `tooMany` up are known not to, and each encode
/// halves the counts in between. For 24 sections, the answers 0 to 23 take
/// five encodes at most to tell apart, so six with the whole. It reads a run
/// of sections that encodes past the bound as having no longer run that fits,
/// as gzip's output grows with its input.
Uint8List? _fittingBody(List<HomeSnapshotSection> sections) {
  final whole = encodeHomeSnapshotBody(sections);
  if (whole.length <= kHomeSnapshotMaxBytes) return whole;
  Uint8List? fitting;
  var fits = 0;
  var tooMany = sections.length;
  while (tooMany - fits > 1) {
    final count = (fits + tooMany) ~/ 2;
    final body = encodeHomeSnapshotBody(sections.sublist(0, count));
    if (body.length <= kHomeSnapshotMaxBytes) {
      fits = count;
      fitting = body;
    } else {
      tooMany = count;
    }
  }
  return fitting;
}

/// The version-1 body of [sections]: UTF-8 JSON, then gzip, of
///
/// ```text
/// {"s":[{"k":<key>,"i":[{"a":<address>,"t":<title>,"p":<poster>,
///   "b":<backdrop>,"l":<logo>,"c":<type>,"y":<year>,"r":<score>}],
///   "w":<shape>}]}
/// ```
///
/// with an absent field left out. A score JSON cannot hold (NaN, or an
/// infinity) is left out as an absent one is. A section's shape is 0 for
/// posters and 1 for wide cards, and 2 more while it is to be judged again
/// ([HomeSnapshotSection.judgeAgain]). A build from before it was kept passes
/// over it, so the version is still 1.
///
/// The one place the body is made: the store runs it on its worker.
@visibleForTesting
Uint8List encodeHomeSnapshotBody(List<HomeSnapshotSection> sections) {
  final body = gzip.encode(
    JsonUtf8Encoder().convert({
      's': [
        for (final section in sections)
          {
            'k': section.key,
            'i': [for (final item in section.items) _itemJson(item)],
            if (section.wide case final wide?)
              'w': (wide ? 1 : 0) + (section.judgeAgain ? 2 : 0),
          },
      ],
    }),
  );
  return body is Uint8List ? body : Uint8List.fromList(body);
}

/// [item] under the body's letters, an absent field left out.
Map<String, Object> _itemJson(HomeSnapshotItem item) {
  final score = item.score;
  return {
    'a': item.address,
    't': item.title,
    'p': ?item.posterUrl,
    'b': ?item.backdropUrl,
    'l': ?item.logoUrl,
    'c': ?item.type,
    'y': ?item.year,
    if (score != null && score.isFinite) 'r': score,
  };
}

/// What reads a body once gzip has given it back: UTF-8, then JSON.
final Converter<List<int>, Object?> _jsonOfUtf8 = utf8.decoder.fuse(
  json.decoder,
);

/// The sections of the version-1 [body], or null when it won't decode: no
/// gzip, no UTF-8 or no JSON (each decoder fails with a [FormatException]),
/// or JSON that is not an object with a list `s`. A title with no string `a`
/// or `t` is left out, and so is a section with no string `k` or no title
/// left (a section with no list `i` has none); any other field of the wrong
/// type reads as none, and so does a shape `w` other than 0 to 3.
List<HomeSnapshotSection>? _sectionsOf(Uint8List body) {
  final Object? decoded;
  try {
    decoded = _jsonOfUtf8.convert(gzip.decode(body));
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  final sections = decoded['s'];
  if (sections is! List<Object?>) return null;
  return [
    for (final section in sections)
      if (section is Map<String, Object?>)
        if (section['k'] case final String key)
          if (_itemsOf(section['i']) case final items when items.isNotEmpty)
            switch (section['w']) {
              final int w when w >= 0 && w <= 3 => HomeSnapshotSection(
                key,
                items,
                wide: w.isOdd,
                judgeAgain: w >= 2,
              ),
              _ => HomeSnapshotSection(key, items),
            },
  ];
}

/// The titles in [items], of a section's `i`.
List<HomeSnapshotItem> _itemsOf(Object? items) => [
  if (items is List<Object?>)
    for (final item in items)
      if (item is Map<String, Object?>)
        if ((item['a'], item['t']) case (
          final String address,
          final String title,
        ))
          HomeSnapshotItem(
            address: address,
            title: title,
            posterUrl: _textOf(item['p']),
            backdropUrl: _textOf(item['b']),
            logoUrl: _textOf(item['l']),
            type: _textOf(item['c']),
            year: switch (item['y']) {
              final int year => year,
              _ => null,
            },
            score: switch (item['r']) {
              final num score => score.toDouble(),
              _ => null,
            },
          ),
];

String? _textOf(Object? value) => value is String ? value : null;
