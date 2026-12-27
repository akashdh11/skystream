/// What the Nuvio runtime keeps in memory (plan 2E-6): each scraper's
/// answers for a while (Ruling 2E-12), and the TMDB ids its lookup found
/// (Ruling 2E-13).
library;

import 'dart:collection';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart' show sha1;
import 'package:sky_core/sky_core.dart' show ExtensionId, RamClass;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import 'nuvio_models.dart';

/// What one scraper's answer is kept under (Ruling 2E-12): the scraper, the
/// title's resolved id, its type, season and episode, the scraper's version,
/// and [nuvioSettingsHash] of the settings it ran with. The settings
/// themselves are never part of it: they can hold a debrid key.
typedef NuvioResultKey = ({
  ExtensionId scraper,
  String id,
  String type,
  int? season,
  int? episode,
  String version,
  String settings,
});

/// The key of [scraper]'s answer for the title [id] of [type] (and [season]
/// and [episode]), run with [settings].
NuvioResultKey nuvioResultKey(
  NuvioScraper scraper, {
  required String id,
  required String type,
  int? season,
  int? episode,
  required Map<String, Object?> settings,
}) => (
  scraper: scraper.id,
  id: id,
  type: type,
  season: season,
  episode: episode,
  version: scraper.version,
  settings: nuvioSettingsHash(settings),
);

/// The scraper id within [scraper], a Nuvio scraper's id: what follows its
/// repository's slug and the `/` ([ExtensionIds.nuvioParts]). Another repository
/// can list the same one, and its scraper is another one then.
String nuvioScraperIdOf(ExtensionId scraper) =>
    ExtensionIds.nuvioParts(scraper).scraperId;

/// The SHA-1, in hex, of [settings]' JSON with the keys of every object in
/// it sorted (Ruling 2E-12): settings saved in another key order are the
/// same settings, and share their answers.
String nuvioSettingsHash(Map<String, Object?> settings) =>
    '${sha1.convert(utf8.encode(jsonEncode(_sorted(settings))))}';

/// [value] with the keys of every map in it sorted, at every depth.
Object? _sorted(Object? value) => switch (value) {
  final Map<Object?, Object?> map => SplayTreeMap<String, Object?>.fromIterable(
    map.keys,
    key: (key) => '$key',
    value: (key) => _sorted(map[key]),
  ),
  final List<Object?> list => [for (final item in list) _sorted(item)],
  _ => value,
};

/// The result cache's byte budget on a device of [ramClass] (the final
/// review's M2): 4, 8 or 16 MiB, as Stremio's answer cache keeps
/// (`StremioCacheLimits.forRamClass`).
int nuvioResultCacheBytes(RamClass ramClass) => switch (ramClass) {
  RamClass.low => 4 * 1024 * 1024,
  RamClass.mid => 8 * 1024 * 1024,
  RamClass.high => 16 * 1024 * 1024,
};

/// What [streams] weigh in the result cache (the final review's M2): 2 bytes
/// for each UTF-16 code unit of their text, every field's, a header's name
/// and value, a subtitle's address, label and language and what was read out
/// of the fields included, and [_streamWeight] bytes a stream for the rest.
int nuvioStreamsWeight(List<NuvioStream> streams) {
  var units = 0;
  void add(String? text) => units += text?.length ?? 0;
  for (final stream in streams) {
    add(stream.url);
    add(stream.title);
    add(stream.name);
    add(stream.quality);
    add(stream.size);
    add(stream.language);
    add(stream.provider);
    add(stream.type);
    add(stream.infoHash);
    add(stream.scraperName);
    add(stream.qualityWords);
    // Often the title itself, and so is what the player gets of it.
    if (!identical(stream.ownText, stream.title)) add(stream.ownText);
    if (!identical(stream.playerTitle, stream.title)) add(stream.playerTitle);
    for (final MapEntry(:key, :value) in (stream.headers ?? const {}).entries) {
      add(key);
      add(value);
    }
    for (final subtitle in stream.subtitles) {
      add(subtitle.url);
      add(subtitle.label);
      add(subtitle.lang);
    }
  }
  return 2 * units + _streamWeight * streams.length;
}

/// What a stream weighs beyond its text.
const _streamWeight = 64;

/// The scrapers' answers, each kept for [ttl] (v2's `NuvioResultCache`,
/// `nuvio_stream_service.dart:63-104`; Ruling 2E-12):
/// - at most [maxEntries], and answers weighing at most [maxBytes] together
///   ([nuvioStreamsWeight], the final review's M2), the least recently used
///   going first until both bounds hold: a lookup that hits makes its entry
///   the youngest. An answer that alone weighs more than [maxBytes] is not
///   kept, and pushes out nothing;
/// - an entry past [ttl] misses, and every one goes at the next store;
/// - only successes are kept (the runtime's rule), empty ones included, so
///   a scraper with nothing for a title is asked again only after [ttl],
///   unless a fan-out is `fresh`; but no empty one that nobody waited for
///   (`NuvioStreamsResolver.streams`).
final class NuvioResultCache {
  /// A cache of at most [maxEntries] answers and [maxBytes] of them: the low
  /// class's budget unless given ([nuvioResultCacheBytes]).
  NuvioResultCache({
    this.maxEntries = 120,
    this.maxBytes = 4 * 1024 * 1024,
    this.ttl = const Duration(minutes: 10),
    Clock? clock,
  }) : _clock = clock ?? const Clock();

  /// Roughly a dozen scrapers across ten episodes (v2's).
  final int maxEntries;

  /// The most the answers kept weigh together.
  final int maxBytes;
  final Duration ttl;
  final Clock _clock;

  /// The entries, the least recently used first.
  final _entries = <NuvioResultKey, _Entry>{};

  /// What the entries kept weigh together.
  int _bytes = 0;

  /// How many entries are kept, expired ones included until the next store.
  int get length => _entries.length;

  /// What the entries kept weigh together, expired ones included until the
  /// next store.
  int get bytes => _bytes;

  /// The keys kept, the least recently used first.
  Iterable<NuvioResultKey> get keys => _entries.keys;

  /// The answer kept under [key], or null when there is none or it has
  /// expired. A hit becomes the youngest entry.
  List<NuvioStream>? lookup(NuvioResultKey key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    if (_clock.now().difference(entry.storedAt) >= ttl) {
      _bytes -= entry.weight;
      return null;
    }
    _entries[key] = entry;
    return entry.streams;
  }

  /// Keeps [streams] under [key]. Every expired entry goes first, then the
  /// key's own, then the least recently used until both bounds hold with it:
  /// a scraper run again replaces its own entry, and costs no other its
  /// place. An answer heavier than [maxBytes] is not kept, and pushes out
  /// nothing.
  void store(NuvioResultKey key, List<NuvioStream> streams) {
    final now = _clock.now();
    final expired = [
      for (final MapEntry(:key, :value) in _entries.entries)
        if (now.difference(value.storedAt) >= ttl) key,
    ];
    expired.forEach(_remove);
    _remove(key);
    final weight = nuvioStreamsWeight(streams);
    if (weight > maxBytes) return;
    while (_entries.isNotEmpty &&
        (_entries.length >= maxEntries || _bytes + weight > maxBytes)) {
      _remove(_entries.keys.first);
    }
    _entries[key] = _Entry(List.unmodifiable(streams), now, weight);
    _bytes += weight;
  }

  /// Drops every answer of [scraper], whose settings changed: with [isShared],
  /// where they are those that v2 left, of the scrapers with that id in every
  /// repository.
  void dropScraper(ExtensionId scraper, {required bool isShared}) {
    final scraperId = nuvioScraperIdOf(scraper);
    final dropped = [
      for (final key in _entries.keys)
        if (key.scraper == scraper ||
            isShared && nuvioScraperIdOf(key.scraper) == scraperId)
          key,
    ];
    dropped.forEach(_remove);
  }

  /// Drops every answer.
  void clear() {
    _entries.clear();
    _bytes = 0;
  }

  void _remove(NuvioResultKey key) {
    final entry = _entries.remove(key);
    if (entry != null) _bytes -= entry.weight;
  }
}

/// One answer kept, when, and what it weighs.
final class _Entry {
  _Entry(this.streams, this.storedAt, this.weight);

  final List<NuvioStream> streams;
  final DateTime storedAt;
  final int weight;
}

/// The TMDB ids the IMDb lookup found, by IMDb id and type (Ruling 2E-13):
/// at most [maxEntries], the least recently used going first. Only an id
/// found is kept, as v2 kept it (`nuvio_tmdb.dart:94, 131`); v2's map had no
/// bound.
final class NuvioIdMemo {
  NuvioIdMemo({this.maxEntries = 256});

  final int maxEntries;

  /// The ids found, the least recently used first.
  final _entries = <(String, String), String>{};

  int get length => _entries.length;

  /// The TMDB id found for [imdbId] as a [type], or null. A hit becomes the
  /// youngest entry.
  String? lookup(String imdbId, String type) {
    final key = (imdbId, type);
    final found = _entries.remove(key);
    if (found != null) _entries[key] = found;
    return found;
  }

  /// Keeps [tmdbId] for [imdbId] as a [type], the least recently used going
  /// while there is no room.
  void store(String imdbId, String type, String tmdbId) {
    final key = (imdbId, type);
    _entries.remove(key);
    while (_entries.isNotEmpty && _entries.length >= maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _entries[key] = tmdbId;
  }

  void clear() => _entries.clear();
}
