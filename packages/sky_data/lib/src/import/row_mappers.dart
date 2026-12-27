import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import '../extensions/removed_address.dart' show removedAddressOf;
import '../models/bookmark.dart';
import '../models/download_models.dart';
import '../models/history_models.dart';
import '../stores/extension_data_store.dart';
import '../stores/extension_records.dart';
import '../stores/extension_settings_home.dart' show kImportedStamp, stampRow;
import 'legacy_extension_state.dart';

// The reasons a row is skipped. They become import notes, so they are short and
// stable, and none of them ever holds a value: the boxes hold stream URLs with
// tokens in them, and a parser's own message quotes what it failed on.
const String _rowNotMap = 'row is not a map';
const String _noUrl = 'row has no url';
const String _noEpisodeUrl = 'episode row has no episode url';
const String _keyNotText = 'key is not a string';
const String _valueNotText = 'value is not a string';
const String _itemNotMap = 'item is not a map';
const String _itemUnreadable = 'item cannot be read';
const String _episodeNotMap = 'episode is not a map';
const String _episodeUnreadable = 'episode cannot be read';

/// The prefix v2 gave the key of an episode's row in `history_box`.
const String _episodePrefix = 'EP_';

/// What a content type reads as when a row names none, as v2's readers had it.
const String _movie = 'movie';

/// An md5 in hex, which is what v2 stored in place of a key over 250
/// characters. Hex is lowercase there, and `$` matches only at the very end.
final RegExp _md5 = RegExp(r'^[0-9a-f]{32}$');

/// What a mapper made of a v2 box: the rows it could use, in the box's order,
/// and the entries it could not.
///
/// The lists cannot be modified.
@immutable
class Mapped<T> {
  const Mapped({required this.rows, required this.skipped});

  /// The rows made from the entries that could be read.
  final List<T> rows;

  /// The entries left out, by Hive key (as text), with a short reason that
  /// never holds a value. The key itself can be a URL, so do not log it.
  final Map<String, String> skipped;
}

Mapped<T> _mapped<T>(List<T> rows, Map<String, String> skipped) => Mapped(
  rows: List<T>.unmodifiable(rows),
  skipped: Map<String, String>.unmodifiable(skipped),
);

String? _text(Object? value) => value is String ? value : null;

int? _number(Object? value) => value is int ? value : null;

/// [value] when it is a string with something in it, else null.
String? _url(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// [value] when it is a string, without the escapes of HTML in it: some sources
/// write `&amp;` in a name, and v2 kept it. The names of downloads lose theirs
/// in [MultimediaItem.fromJson], so that is what reads these too.
String? _name(Object? value) => value is String && value.contains('&')
    ? MultimediaItem.fromJson({'title': value}).title
    : _text(value);

/// Maps v2's `history_box` into the rows of the history tables: the title rows,
/// and the `EP_` rows of the episodes played.
///
/// **Rows.** A row's fields are its `entry` (v2 wrote the same 21 fields under
/// the title's key and under the `EP_` key). The full URLs come from the
/// entries, never from the keys, because v2 keyed a URL over 250 characters by
/// its md5. A title row's URL is `entry['url']`. An `EP_` row's `titleUrl` is
/// `entry['url']` as well, and its episode URL is `entry['lastEpisodeUrl']`,
/// else its key without the prefix when that is not an md5, which hides the
/// URL. A row with no usable URL is skipped. A non-map row is skipped.
///
/// **TMDB's titles** (5A-R6). v2 gave them no address, so they all shared one
/// row, of the title played last, and one `EP_` row. A row without an address
/// whose `source` is there and empty is such a title's. It comes out under the
/// key of its TMDB number (`tmdb:movie:1`, `tmdb:tv:1`, `tmdb:tv:1:2:3`) and
/// with `tmdb` as its source, each row by its own number, season and episode:
/// the two can be of different titles. A row without the `source` field is
/// v2.8's, and is skipped: an AniList title has a number too, and nothing says
/// whose this one is.
///
/// **Names** lose the escapes of HTML that v2 kept, as `&amp;`.
///
/// **Salvage.** A tester's box is messy, so a row is read as far as it can be.
/// A timestamp, position or duration that is not an int is 0 (v2's readers
/// said `(x as int?) ?? 0`); `tmdbId`, `season` and `episode` keep an int and
/// are otherwise null; a title or poster that is not a string is empty and any
/// other text that is not a string is null. The content type is the stored
/// string: `type`, else `contentType`, else `movie`, as `HistoryItem.fromMap`
/// reads it. A row under an int key (v2 never wrote one) maps through its
/// `url`.
///
/// It is a pure function of the box: it does no I/O, reads no clock, does not
/// change the box, and never throws. Two rows that name the same URL (v2 always
/// keyed a URL the same way, so only a damaged or edited box has them) both come
/// out, in the box's order, and the later one replaces the earlier when they are
/// written.
({Mapped<HistoryEntry> titles, Mapped<EpisodeProgressEntry> episodes})
mapHistory(Map<Object, Object?> box) {
  final titles = <HistoryEntry>[];
  final titlesSkipped = <String, String>{};
  final episodes = <EpisodeProgressEntry>[];
  final episodesSkipped = <String, String>{};

  for (final MapEntry(:key, :value) in box.entries) {
    final episodeKey = key is String && key.startsWith(_episodePrefix)
        ? key
        : null;
    final skipped = episodeKey == null ? titlesSkipped : episodesSkipped;
    if (value is! Map) {
      skipped['$key'] = _rowNotMap;
      continue;
    }
    final tmdb = _tmdbKeysOf(value);
    if (episodeKey == null) {
      final url = tmdb?.title ?? _url(value['url']);
      if (url == null) {
        skipped['$key'] = _noUrl;
        continue;
      }
      titles.add(_titleEntry(url, value, tmdb));
      continue;
    }
    final episodeUrl = tmdb == null
        ? _episodeUrl(episodeKey, value)
        : tmdb.episode;
    if (episodeUrl == null) {
      skipped[episodeKey] = _noEpisodeUrl;
      continue;
    }
    final titleUrl = tmdb?.title ?? _url(value['url']);
    if (titleUrl == null) {
      skipped[episodeKey] = _noUrl;
      continue;
    }
    episodes.add(_episodeEntry(episodeUrl, titleUrl, value));
  }
  return (
    titles: _mapped(titles, titlesSkipped),
    episodes: _mapped(episodes, episodesSkipped),
  );
}

/// The keys of the TMDB title that [row] is of, and of its episode, or null
/// when it isn't one of v2's TMDB titles: see [mapHistory].
({String title, String? episode})? _tmdbKeysOf(Map<dynamic, dynamic> row) {
  final id = _number(row['tmdbId']);
  final source = row['source'];
  if (id == null || _url(row['url']) != null) return null;
  if (!row.containsKey('source') || source != null && source != '') return null;
  // As `downloadKeyOf` tells them apart.
  final isFilm =
      MultimediaItem.parseContentType(_contentTypeOf(row)) ==
      MultimediaContentType.movie;
  final kind = isFilm ? TmdbKind.movie : TmdbKind.tv;
  final title = titleKeyOf(TmdbTitle(kind, id));
  if (title == null) return null;
  final season = _number(row['season']);
  final episode = _number(row['episode']);
  final key = '$title:$season:$episode';
  return (title: title, episode: parseTmdbKey(key) == null ? null : key);
}

String _contentTypeOf(Map<dynamic, dynamic> row) =>
    _text(row['type']) ?? _text(row['contentType']) ?? _movie;

HistoryEntry _titleEntry(
  String titleUrl,
  Map<dynamic, dynamic> row,
  ({String title, String? episode})? tmdb,
) => HistoryEntry(
  titleUrl: titleUrl,
  title: _name(row['title']) ?? '',
  posterUrl: _text(row['posterUrl']) ?? '',
  bannerUrl: _text(row['bannerUrl']),
  description: _text(row['description']),
  contentType: _contentTypeOf(row),
  provider: _text(row['provider']),
  tmdbId: _number(row['tmdbId']),
  imdbId: _text(row['imdbId']),
  source: tmdb == null ? _text(row['source']) : kTmdbItemSource,
  addonUrl: _text(row['addonUrl']),
  addonType: _text(row['addonType']),
  positionMs: _number(row['position']) ?? 0,
  durationMs: _number(row['duration']) ?? 0,
  lastStreamUrl: _text(row['lastStreamUrl']),
  lastEpisodeUrl: tmdb == null ? _text(row['lastEpisodeUrl']) : tmdb.episode,
  season: _number(row['season']),
  episode: _number(row['episode']),
  episodeTitle: _name(row['episodeTitle']),
  episodePosterUrl: _text(row['episodePosterUrl']),
  updatedAtMs: _number(row['timestamp']) ?? 0,
);

EpisodeProgressEntry _episodeEntry(
  String episodeUrl,
  String titleUrl,
  Map<dynamic, dynamic> row,
) => EpisodeProgressEntry(
  episodeUrl: episodeUrl,
  titleUrl: titleUrl,
  season: _number(row['season']),
  episode: _number(row['episode']),
  episodeTitle: _name(row['episodeTitle']),
  episodePosterUrl: _text(row['episodePosterUrl']),
  lastStreamUrl: _text(row['lastStreamUrl']),
  positionMs: _number(row['position']) ?? 0,
  durationMs: _number(row['duration']) ?? 0,
  updatedAtMs: _number(row['timestamp']) ?? 0,
);

/// The URL of the episode an `EP_` row is for: the entry's `lastEpisodeUrl`,
/// else [key] without the prefix, unless that is empty or an md5. Null when the
/// URL cannot be known.
String? _episodeUrl(String key, Map<dynamic, dynamic> row) {
  final entered = _url(row['lastEpisodeUrl']);
  if (entered != null) return entered;
  final fromKey = key.substring(_episodePrefix.length);
  return fromKey.isEmpty || _md5.hasMatch(fromKey) ? null : fromKey;
}

/// Maps v2's `library_box` into bookmarks.
///
/// A bookmark's fields are the row's: `url` (the full URL, since v2 keyed one
/// over 250 characters by its md5), `title`, `posterUrl`, `bannerUrl`,
/// `description` and `provider`. Its `legacyKey` is the Hive key as it was, which
/// is the order v2 listed the library in. Its content type is the stored
/// string, `type`, else `contentType`, else `movie`, as `getLibraryItems` reads
/// it. Its title loses the escapes of HTML that v2 kept, as `&amp;`. v2 kept no
/// time, so every bookmark is added at [importedAtMs].
///
/// A row with no usable `url`, or that is not a map, is skipped. Like
/// [mapHistory], it reads what it can of a messy row (a title or poster that
/// is not a string is empty, any other text that is not a string is null),
/// never throws, does no I/O, and does not change the box. A row under an int
/// key maps, with the key's text as its `legacyKey`.
Mapped<Bookmark> mapLibrary(
  Map<Object, Object?> box, {
  required int importedAtMs,
}) {
  final rows = <Bookmark>[];
  final skipped = <String, String>{};
  for (final MapEntry(:key, :value) in box.entries) {
    if (value is! Map) {
      skipped['$key'] = _rowNotMap;
      continue;
    }
    final url = _url(value['url']);
    if (url == null) {
      skipped['$key'] = _noUrl;
      continue;
    }
    rows.add(
      Bookmark(
        url: url,
        legacyKey: '$key',
        title: _name(value['title']) ?? '',
        posterUrl: _text(value['posterUrl']) ?? '',
        bannerUrl: _text(value['bannerUrl']),
        description: _text(value['description']),
        contentType: _contentTypeOf(value),
        provider: _text(value['provider']),
        addedAtMs: importedAtMs,
      ),
    );
  }
  return _mapped(rows, skipped);
}

/// Maps v2's `download_metadata_box` into download records.
///
/// A row is `{item, episode, timestamp}` under the task id
/// (`storage_service.dart:916-927`). The item and the episode are read as v2's
/// downloads list read them (`downloads_provider.dart` at f5523ae0), by
/// `MultimediaItem.fromJson` and `Episode.fromJson`, and the record is made as
/// a download's start makes it, by `DownloadRecord.of`, so the title is the
/// slim snapshot a save would keep. `createdAtMs` is the `timestamp` when it is
/// an int, else 0.
///
/// Its key is `v2DownloadKeyOf`'s: the number of a CloudStream entry can be one
/// that v2 only counted. A title without an address goes by its TMDB key,
/// unless it is AniList's, and gets `tmdb` as its source: v2 left that empty,
/// and nothing could open the title without it.
///
/// None has a state: the box doesn't say how far a download came.
///
/// A row whose item or episode cannot be read (v2's reader threw on it) is
/// skipped, and so is a row under a key that is not a string, which v2 could
/// never have looked up. Nothing throws.
///
/// This reads and slims whole items, with their cast, streams and
/// recommendations, which takes real time for a large box, so call it in the
/// isolate that parsed the box. A title's snapshot key (`itemHash`) is not
/// worked out here; it is made on first use, wherever that is. Touch
/// `title.snapshotKey` in the same isolate to have it made there, and it stays
/// made when the records are sent back.
Mapped<DownloadRecord> mapDownloads(Map<Object, Object?> box) {
  final rows = <DownloadRecord>[];
  final skipped = <String, String>{};
  for (final MapEntry(:key, :value) in box.entries) {
    if (key is! String) {
      skipped['$key'] = _keyNotText;
      continue;
    }
    if (value is! Map) {
      skipped[key] = _rowNotMap;
      continue;
    }
    final (:record, :reason) = _download(key, value);
    if (record != null) rows.add(record);
    if (reason != null) skipped[key] = reason;
  }
  return _mapped(rows, skipped);
}

/// The record of the download [taskId], or why there is none.
({DownloadRecord? record, String? reason}) _download(
  String taskId,
  Map<dynamic, dynamic> row,
) {
  final itemJson = row['item'];
  if (itemJson is! Map) return (record: null, reason: _itemNotMap);
  final MultimediaItem item;
  try {
    item = MultimediaItem.fromJson(Map<String, dynamic>.from(itemJson));
  } catch (_) {
    return (record: null, reason: _itemUnreadable);
  }

  final episodeJson = row['episode'];
  Episode? episode;
  if (episodeJson != null) {
    if (episodeJson is! Map) return (record: null, reason: _episodeNotMap);
    try {
      episode = Episode.fromJson(Map<String, dynamic>.from(episodeJson));
    } catch (_) {
      return (record: null, reason: _episodeUnreadable);
    }
  }

  try {
    final key = v2DownloadKeyOf(item, episode);
    final isTmdb = parseTmdbKey(key.title) != null;
    return (
      record: DownloadRecord.of(
        taskId: taskId,
        item: isTmdb ? item.copyWith(source: kTmdbItemSource) : item,
        episode: episode,
        createdAtMs: _number(row['timestamp']) ?? 0,
        key: key,
      ),
      reason: null,
    );
  } catch (_) {
    return (record: null, reason: _itemUnreadable);
  }
}

/// The names in [row], one of the downloads box, as the source wrote them, with
/// the escapes that [mapDownloads] takes out: v2 made the file's path of them.
/// Null when it has no title.
({String title, String? episode})? v2NamesOf(Object? row) {
  if (row is! Map) return null;
  final title = switch (row['item']) {
    {'title': final String title} => title,
    _ => null,
  };
  final episode = switch (row['episode']) {
    {'name': final String name} => name,
    _ => null,
  };
  return title == null ? null : (title: title, episode: episode);
}

/// Maps v2's `extension_data_box` into key and value pairs.
///
/// Only a string key with a string value becomes a row, an empty value
/// included: that is all v2's `getExtensionData` (`box.get(key) as String?`)
/// could read. Any other entry is skipped. A key is kept whole, whether it is
/// `<namespace>::<key>`, `<package>:<key>` or a flat key from before keys were
/// attributed. Pure, and never throws.
Mapped<(String key, String value)> mapExtensionData(Map<Object, Object?> box) {
  final rows = <(String key, String value)>[];
  final skipped = <String, String>{};
  for (final MapEntry(:key, :value) in box.entries) {
    if (key is! String) {
      skipped['$key'] = _keyNotText;
    } else if (value is! String) {
      skipped[key] = _valueNotText;
    } else {
      rows.add((key, value));
    }
  }
  return _mapped(rows, skipped);
}

/// The rows the `extensions` step writes, made from v2's extension state, and
/// how many entries were left out as repeats.
///
/// A repeat is an entry whose key another entry already named: the first is
/// kept (repositories by system and trimmed address, plugins by id).
@internal
final class ExtensionImportRows {
  ExtensionImportRows._(
    this.repositories,
    this.plugins,
    this.failures,
    this.data,
    this.stamps,
    this.storages,
    this.repeats,
  );

  final List<ExtensionRepositoriesCompanion> repositories;
  final List<ExtensionPluginsCompanion> plugins;
  final List<ExtensionFailuresCompanion> failures;
  final List<ExtensionDataCompanion> data;

  /// Whose settings each installed SkyStream plugin has. They aren't written as
  /// the other rows are, over what is there: `insertStamps`.
  final List<ExtensionDataCompanion> stamps;

  /// The installed SkyStream plugins whose storage v2 kept under a namespace
  /// that is another name's in v3 (`ExtensionDataStore.skyStreamOwners`): it is
  /// moved to their own, for they are the only ones that wrote there. Where two
  /// installed plugins shared one, nobody can say whose it is, and it stays with
  /// the name that is spelled with the dots.
  final List<String> storages;

  /// The entries left out because an earlier one had the same key.
  final int repeats;

  /// The rows of the tables, together, but for the [stamps]: v2 has no entry
  /// for one.
  int get length =>
      repositories.length + plugins.length + failures.length + data.length;

  /// The keys of [data] and [stamps], for counting only the rows the step wrote.
  List<String> get dataKeys => [
    for (final row in data.followedBy(stamps)) row.key.value,
  ];
}

/// Plans the rows of the `extensions` step (Ruling 2C-16). Pure.
///
/// Each installed SkyStream plugin's settings get their stamp (plan 6C, 6C-13):
/// the address v2 recorded for its copy, or, where it recorded none, the mark
/// that says so, by which they stay for the first repository of this import that
/// updates it. The address the row gets for one of those is a guess, and none
/// to give settings away by. Those of a plugin that isn't installed get none.
///
/// [now] stamps what v2 kept no time for. [customBaseUrl] gives a SkyStream
/// package's custom base address, as the settings step imported it.
///
/// [broughtAt] stamps the repositories without a time and the settings' stamps
/// in place of [now]. A repository that v3 has and v2 hadn't must be younger
/// than both: it is no repository of this import.
@internal
ExtensionImportRows planExtensionRows(
  LegacyExtensionState state, {
  required DateTime now,
  required String? Function(String packageName) customBaseUrl,
  DateTime? broughtAt,
}) {
  final nowMs = now.millisecondsSinceEpoch;
  final brought = broughtAt ?? now;
  var repeats = 0;

  // --- Repositories ---
  final repositories = <ExtensionRepositoriesCompanion>[];
  final taken = <String>{};
  // The next position of each system: its rows in the order they are added.
  final next = <ExtensionSystem, int>{};

  bool addRepository(
    ExtensionSystem system,
    String address, {
    required String kind,
    String status = ExtensionRepository.activeState,
    String? name,
    bool enabled = true,
    DateTime? addedAt,
    DateTime? lastCheckedAt,
    DateTime? lastUpdatedAt,
    String? listingJson,
  }) {
    final url = system == ExtensionSystem.stremio
        ? ExtensionIds.normalizeStremioAddress(address)
        : address.trim();
    if (url.isEmpty) return false;
    if (!taken.add('${system.name}\u0000$url')) {
      repeats++;
      return false;
    }
    // A removed one is remembered without its address (plan 6C, 6C-R20).
    final isRemoved = status == ExtensionRepository.removedState;
    final position = next[system] ?? 0;
    next[system] = position + 1;
    repositories.add(
      ExtensionRepositoriesCompanion(
        system: Value(system.name),
        url: Value(isRemoved ? removedAddressOf(url) : url),
        kind: Value(kind),
        state: Value(status),
        name: Value(name),
        addedAtMs: Value((addedAt ?? brought).millisecondsSinceEpoch),
        lastCheckedAtMs: Value(lastCheckedAt?.millisecondsSinceEpoch),
        position: Value(position),
        enabled: Value(enabled),
        lastUpdatedAtMs: Value(lastUpdatedAt?.millisecondsSinceEpoch),
        listingJson: Value(listingJson),
      ),
    );
    return true;
  }

  final sky = state.skyStream;
  for (final url in sky.repositories) {
    addRepository(
      ExtensionSystem.skystream,
      url,
      kind: ExtensionRepository.repositoryKind,
    );
  }
  for (final MapEntry(key: address, value: listed) in sky.collections.entries) {
    addRepository(
      ExtensionSystem.skystream,
      address,
      kind: ExtensionRepository.collectionKind,
      listingJson: jsonEncode(listed),
    );
  }
  // An address both saved and removed is in use: its saved row, written first,
  // is active, and its removed entry is a repeat, as in CloudStream.
  for (final url in sky.removedRepositories) {
    addRepository(
      ExtensionSystem.skystream,
      url,
      kind: ExtensionRepository.repositoryKind,
      status: ExtensionRepository.removedState,
    );
  }

  final cs = state.cloudStream;
  for (final repository in cs.repositories) {
    addRepository(
      ExtensionSystem.cloudstream,
      repository.url,
      kind: ExtensionRepository.repositoryKind,
      name: repository.name,
      listingJson: repository.listingJson,
    );
  }
  for (final url in cs.removedRepositories) {
    addRepository(
      ExtensionSystem.cloudstream,
      url,
      kind: ExtensionRepository.repositoryKind,
      status: ExtensionRepository.removedState,
    );
  }

  // Only the kept Nuvio repositories have choices: a repeat's are dropped.
  final keptNuvio = <LegacyNuvioRepository>[];
  for (final repository in state.nuvio.repositories) {
    final kept = addRepository(
      ExtensionSystem.nuvio,
      repository.manifestUrl,
      kind: ExtensionRepository.repositoryKind,
      addedAt: repository.addedAt,
      lastCheckedAt: repository.lastCheckedAt,
      lastUpdatedAt: repository.lastUpdatedAt,
      listingJson: repository.manifestJson,
    );
    if (kept) keptNuvio.add(repository);
  }

  for (final addon in state.stremio.addons) {
    addRepository(
      ExtensionSystem.stremio,
      addon.manifestUrl,
      kind: ExtensionRepository.addonKind,
      enabled: addon.enabled,
      addedAt: addon.addedAt,
      listingJson: addon.manifestJson,
    );
  }

  // --- Plugins and failures ---
  // By id; an installed row replaces a seen one but keeps its `seenAt`.
  final plugins = <String, ExtensionPluginsCompanion>{};
  final failures = <ExtensionFailuresCompanion>[];

  String? trimmedOrNull(String? text) {
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  void addPlugin(
    ExtensionId id, {
    String? repositoryUrl,
    String? installedVersion,
    bool enabled = true,
    String? customBaseUrl,
    int? seenAtMs,
    String? name,
    String? detailsJson,
  }) {
    final key = id.key;
    final seen = plugins[key];
    if (seen != null) {
      final replacesSeen =
          seen.installedVersion.value == null && installedVersion != null;
      if (!replacesSeen) {
        repeats++;
        return;
      }
      seenAtMs = seen.seenAtMs.value;
    }
    plugins[key] = ExtensionPluginsCompanion(
      system: Value(id.system.name),
      packageName: Value(id.id),
      repositoryUrl: Value(trimmedOrNull(repositoryUrl)),
      installedVersion: Value(installedVersion),
      enabled: Value(enabled),
      customBaseUrl: Value(customBaseUrl),
      seenAtMs: Value(seenAtMs),
      name: Value(name),
      detailsJson: Value(detailsJson),
    );
  }

  // Seen first: an installed plugin then replaces its seen row and keeps
  // its `seenAt`.
  for (final MapEntry(key: repository, value: packages)
      in sky.seenPackages.entries) {
    for (final packageName in packages) {
      addPlugin(
        ExtensionIds.skyStream(packageName),
        repositoryUrl: repository,
        seenAtMs: nowMs,
      );
    }
  }

  // v2 pinned an install's repository only when exactly one repository
  // listed the package.
  final listedBy = <String, Set<String>>{};
  for (final MapEntry(key: repository, value: packages)
      in sky.seenPackages.entries) {
    for (final packageName in packages) {
      (listedBy[packageName] ??= {}).add(repository.trim());
    }
  }
  // Whose settings each installed plugin has. Of two copies of one name the
  // first is kept, here as among the rows.
  final homes = <String, String>{};
  for (final plugin in sky.plugins) {
    final listed = listedBy[plugin.packageName];
    homes.putIfAbsent(
      plugin.packageName,
      () => switch (trimmedOrNull(plugin.repositoryUrl)) {
        final recorded? => addressKeyOf(recorded),
        null => kImportedStamp,
      },
    );
    addPlugin(
      ExtensionIds.skyStream(plugin.packageName),
      repositoryUrl:
          trimmedOrNull(plugin.repositoryUrl) ??
          (listed != null && listed.length == 1 ? listed.single : null),
      installedVersion: '${plugin.version}',
      customBaseUrl: customBaseUrl(plugin.packageName),
      name: plugin.name,
      detailsJson: plugin.detailsJson,
    );
  }
  for (final plugin in cs.plugins) {
    final id = ExtensionIds.cloudStream(
      plugin.repositoryUrl,
      plugin.internalName,
    );
    final before = plugins.length;
    addPlugin(
      id,
      repositoryUrl: plugin.repositoryUrl,
      installedVersion: '${plugin.version}',
      name: plugin.name,
      detailsJson: plugin.detailsJson,
    );
    final error = plugin.loadError;
    // Only the plugin row that was kept has a failure.
    if (error != null && plugins.length > before) {
      failures.add(
        ExtensionFailuresCompanion(
          system: Value(id.system.name),
          packageName: Value(id.id),
          kind: const Value(ExtensionFailureKinds.load),
          message: Value(redactAndCut(error)),
          failedAtMs: Value(nowMs),
          attempts: const Value(1),
          appVersion: Value(plugin.loadErrorVersion),
        ),
      );
    }
  }

  final data = <ExtensionDataCompanion>[];
  final stamps = [
    for (final MapEntry(key: name, value: address) in homes.entries)
      stampRow(name, (address: address, atMs: brought.millisecondsSinceEpoch)),
  ];
  final namespaces = <String, List<String>>{};
  for (final name in homes.keys) {
    (namespaces[ExtensionDataStore.v2StorageNamespace(name)] ??= []).add(name);
  }
  final storages = [
    for (final MapEntry(key: namespace, value: names) in namespaces.entries)
      if (names case [final only]
          when ExtensionDataStore.skyStreamOwners(only).last != namespace)
        only,
  ];
  for (final repository in keptNuvio) {
    final disabled = repository.disabled.toSet();
    for (final scraper in [
      ...repository.disabled,
      ...repository.enabledOverrides.where((id) => !disabled.contains(id)),
    ]) {
      addPlugin(
        ExtensionIds.nuvio(repository.manifestUrl, scraper),
        repositoryUrl: repository.manifestUrl,
        enabled: !disabled.contains(scraper),
      );
    }
  }
  // Under the key and owner `nuvio/<scraperId>`, one for all that list the id,
  // as v2 had them; which repositories go on using it `NuvioSettingsStore` notes
  // once the import is through (6G-R18). A setting can hold a credential, and
  // the `/` is in no package name or storage namespace, so no key a SkyStream
  // plugin forms is one or starts like one, and none of the extensionData
  // step's `nuvio:<k>` rows is replaced.
  for (final MapEntry(key: scraper, value: settings)
      in state.nuvio.scraperSettings.entries) {
    final key = 'nuvio/$scraper';
    data.add(extensionDataRow(key, settings, updatedAtMs: nowMs, owner: key));
  }

  return ExtensionImportRows._(
    repositories,
    plugins.values.toList(),
    failures,
    data,
    stamps,
    storages,
    repeats,
  );
}
