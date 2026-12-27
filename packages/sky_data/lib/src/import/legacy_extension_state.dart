import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../extensions/extension_ids.dart';

/// Where [readLegacyExtensionState] reads v2's SharedPreferences keys from.
///
/// [get] gives a key's value as v2 stored it, without the `flutter.` prefix,
/// or null when there is none. The source only reads; the reader checks every
/// type itself.
abstract interface class LegacyPrefsSource {
  Future<Object?> get(String key);
}

/// What v2 kept for the four extension systems, as one immutable value.
///
/// Values are as v2 stored them: nothing is trimmed or normalised, with two
/// exceptions. An address that is empty after trimming is left out, and
/// Nuvio's `disabled` and `enabledOverrides` scraper ids are trimmed, their
/// blanks dropped, as v2's own reader (`_stringList`) read them. Times are
/// UTC, and null when missing or unreadable.
final class LegacyExtensionState {
  const LegacyExtensionState({
    required this.skyStream,
    required this.cloudStream,
    required this.nuvio,
    required this.stremio,
    this.passedOver = const [],
    this.passedOverFor = const {},
    this.areKeysUnread = false,
    this.isListUnread = false,
  });

  final LegacySkyStreamState skyStream;
  final LegacyCloudStreamState cloudStream;
  final LegacyNuvioState nuvio;
  final LegacyStremioState stremio;

  /// The extensions that v2 had installed and that can't be taken over: the
  /// folder of a SkyStream plugin whose `meta.json` doesn't read, by its name,
  /// and an entry of CloudStream's `installed.json` whose file is gone. Null for
  /// an entry that doesn't say whose it is.
  final List<ExtensionId?> passedOver;

  /// How many of [passedOver] there are for each reason, in fixed words.
  final Map<String, int> passedOverFor;

  /// Whether nobody can say what v2 had installed: the folder of SkyStream's
  /// plugins is there and can't be listed, or one of CloudStream's two lists is
  /// there and doesn't read. The rest is here.
  final bool isListUnread;

  /// Whether not one of v2's keys could be read: its preferences don't open, as
  /// after a crash that left their file half-written on Windows or Linux. What
  /// the keys say is then missing here, and only the folders speak.
  final bool areKeysUnread;

  /// Whether every part holds nothing but its defaults: both switches true,
  /// every list and map empty and every optional value null.
  bool get isEmpty =>
      skyStream._isEmpty &&
      cloudStream._isEmpty &&
      nuvio._isEmpty &&
      stremio.addons.isEmpty;
}

/// SkyStream's keys and plugin folders.
final class LegacySkyStreamState {
  LegacySkyStreamState({
    required List<String> repositories,
    required List<String> removedRepositories,
    required Map<String, List<String>> collections,
    required Map<String, List<String>> seenPackages,
    required List<LegacySkyStreamPlugin> plugins,
  }) : repositories = List.unmodifiable(repositories),
       removedRepositories = List.unmodifiable(removedRepositories),
       collections = _frozenMap(collections),
       seenPackages = _frozenMap(seenPackages),
       plugins = List.unmodifiable(plugins);

  /// `extension_repo_urls`, in order.
  final List<String> repositories;

  /// `extension_removed_repo_urls`. It can hold an address that
  /// [repositories] holds too; both are as stored.
  final List<String> removedRepositories;

  /// `extension_collections`: each collection's address, with the repository
  /// URLs it listed.
  final Map<String, List<String>> collections;

  /// `extension_seen_plugins`: each repository's URL, with the package names
  /// it was seen to list.
  final Map<String, List<String>> seenPackages;

  /// The plugin folders, sorted by [LegacySkyStreamPlugin.packageName].
  final List<LegacySkyStreamPlugin> plugins;

  bool get _isEmpty =>
      repositories.isEmpty &&
      removedRepositories.isEmpty &&
      collections.isEmpty &&
      seenPackages.isEmpty &&
      plugins.isEmpty;
}

/// One folder of `extensions/plugin/`.
final class LegacySkyStreamPlugin {
  const LegacySkyStreamPlugin({
    required this.packageName,
    required this.name,
    required this.version,
    required this.repositoryUrl,
    required this.detailsJson,
  });

  final String packageName;
  final String? name;

  /// The `version` of the file; 1 when it has none.
  final int version;

  /// Where the plugin was installed from; null when unknown.
  final String? repositoryUrl;

  /// The text of `meta.json`, or of `plugin.json` when there is no
  /// `meta.json`, exactly as read.
  final String detailsJson;
}

/// CloudStream's keys and files.
final class LegacyCloudStreamState {
  LegacyCloudStreamState({
    required this.enabled,
    required this.homeProvider,
    required List<String> removedRepositories,
    required List<LegacyCloudStreamRepository> repositories,
    required List<LegacyCloudStreamPlugin> plugins,
  }) : removedRepositories = List.unmodifiable(removedRepositories),
       repositories = List.unmodifiable(repositories),
       plugins = List.unmodifiable(plugins);

  /// `cloudstream_enabled_v1`; true when missing.
  final bool enabled;

  /// `cloudstream_home_provider_v1`.
  final String? homeProvider;

  /// `cloudstream_removed_repos_v1`.
  final List<String> removedRepositories;

  /// The entries of `cloudstream_repos_v1` when any reads, else those of
  /// `repositories.json`.
  final List<LegacyCloudStreamRepository> repositories;

  /// The entries of `installed.json` whose file exists, in file order.
  final List<LegacyCloudStreamPlugin> plugins;

  bool get _isEmpty =>
      enabled &&
      homeProvider == null &&
      removedRepositories.isEmpty &&
      repositories.isEmpty &&
      plugins.isEmpty;
}

/// A CloudStream repository with its listing.
final class LegacyCloudStreamRepository {
  const LegacyCloudStreamRepository({
    required this.url,
    required this.name,
    required this.listingJson,
  });

  final String url;
  final String? name;

  /// The entry, re-encoded with `jsonEncode`.
  final String listingJson;
}

/// An installed CloudStream plugin.
final class LegacyCloudStreamPlugin {
  const LegacyCloudStreamPlugin({
    required this.repositoryUrl,
    required this.internalName,
    required this.name,
    required this.version,
    required this.detailsJson,
    required this.loadError,
    required this.loadErrorVersion,
  });

  final String repositoryUrl;
  final String internalName;
  final String? name;

  /// The info's `version`; 0 when it has none, as in v2.
  final int version;

  /// The entry in v2's current shape: `info`, `repositoryUrl`, `file` (relative
  /// to the CloudStream folder), `providers`, `extractors` and `hasSettings`.
  /// It never holds the load error.
  final String detailsJson;

  /// Raw error text. It is not for storing as it is.
  final String? loadError;
  final String? loadErrorVersion;
}

/// Nuvio's keys.
final class LegacyNuvioState {
  LegacyNuvioState({
    required this.enabled,
    required this.tmdbApiKey,
    required List<LegacyNuvioRepository> repositories,
    required Map<String, String> scraperSettings,
  }) : repositories = List.unmodifiable(repositories),
       scraperSettings = Map.unmodifiable(scraperSettings);

  /// `nuvio_enabled_v1`; true when missing.
  final bool enabled;

  /// `nuvio_tmdb_api_key`; null when missing or empty.
  final String? tmdbApiKey;

  /// `nuvio_repos_v1`, in order.
  final List<LegacyNuvioRepository> repositories;

  /// Each scraper id with its settings, a JSON object's text. Only the ids
  /// that a repository names, and only non-empty settings.
  final Map<String, String> scraperSettings;

  bool get _isEmpty =>
      enabled &&
      tmdbApiKey == null &&
      repositories.isEmpty &&
      scraperSettings.isEmpty;
}

/// A Nuvio repository.
final class LegacyNuvioRepository {
  LegacyNuvioRepository({
    required this.manifestUrl,
    required this.addedAt,
    required this.lastCheckedAt,
    required this.lastUpdatedAt,
    required this.manifestJson,
    required List<String> disabled,
    required List<String> enabledOverrides,
  }) : disabled = List.unmodifiable(disabled),
       enabledOverrides = List.unmodifiable(enabledOverrides);

  final String manifestUrl;
  final DateTime? addedAt;
  final DateTime? lastCheckedAt;
  final DateTime? lastUpdatedAt;

  /// The `manifest` object re-encoded; null when it was missing or not an
  /// object.
  final String? manifestJson;

  /// The scraper ids switched off, as v2 read them (trimmed, blanks dropped).
  final List<String> disabled;

  /// The scraper ids switched on against their manifest.
  final List<String> enabledOverrides;
}

/// Stremio's add-ons.
final class LegacyStremioState {
  LegacyStremioState({required List<LegacyStremioAddon> addons})
    : addons = List.unmodifiable(addons);

  /// `stremio_addons_v2`, in order; the order is the priority.
  final List<LegacyStremioAddon> addons;
}

/// A Stremio add-on.
final class LegacyStremioAddon {
  const LegacyStremioAddon({
    required this.manifestUrl,
    required this.enabled,
    required this.addedAt,
    required this.manifestJson,
  });

  final String manifestUrl;
  final bool enabled;
  final DateTime? addedAt;

  /// The `manifest` object re-encoded; null when it was missing or not an
  /// object.
  final String? manifestJson;
}

Map<String, List<String>> _frozenMap(Map<String, List<String>> source) =>
    Map.unmodifiable({
      for (final e in source.entries) e.key: List<String>.unmodifiable(e.value),
    });

const String _repoUrlsKey = 'extension_repo_urls';
const String _collectionsKey = 'extension_collections';
const String _removedRepoUrlsKey = 'extension_removed_repo_urls';
const String _seenPluginsKey = 'extension_seen_plugins';
const String _csEnabledKey = 'cloudstream_enabled_v1';
const String _csHomeKey = 'cloudstream_home_provider_v1';
const String _csRemovedKey = 'cloudstream_removed_repos_v1';
const String _csReposKey = 'cloudstream_repos_v1';
const String _nuvioReposKey = 'nuvio_repos_v1';
const String _nuvioEnabledKey = 'nuvio_enabled_v1';
const String _nuvioTmdbKey = 'nuvio_tmdb_api_key';
const String _nuvioSettingsPrefix = 'nuvio_scraper_settings_';
const String _stremioKey = 'stremio_addons_v2';

/// Reads v2's extension state: the keys of [prefs] and the files under
/// [support]. It writes nothing and never throws for bad data: what does not
/// read is skipped, and told where something installed is lost with it
/// ([LegacyExtensionState.passedOver], [LegacyExtensionState.isListUnread]). A missing [support] has no files to give, and the keys
/// are still read. An error that [prefs] throws for some of the keys fails the
/// read; when it throws for all of them, the files are read without them
/// ([LegacyExtensionState.areKeysUnread]).
///
/// The keys are read here. The files and their JSON are read and parsed in an
/// isolate, as are the Nuvio scraper settings, which are read by id once the
/// repositories name them.
Future<LegacyExtensionState> readLegacyExtensionState({
  required LegacyPrefsSource prefs,
  required Directory support,
}) async {
  var hasAnswered = false;
  (Object, StackTrace)? failure;
  Future<Object?> get(String key) async {
    try {
      final value = await prefs.get(key);
      hasAnswered = true;
      return value;
    } on Object catch (error, stack) {
      failure ??= (error, stack);
      return null;
    }
  }

  final raw = _Raw(
    repoUrls: _stringList(await get(_repoUrlsKey)),
    collections: _string(await get(_collectionsKey)),
    removedRepoUrls: _stringList(await get(_removedRepoUrlsKey)),
    seenPlugins: _string(await get(_seenPluginsKey)),
    csEnabled: _bool(await get(_csEnabledKey)) ?? true,
    csHome: _string(await get(_csHomeKey)),
    csRemoved: _stringList(await get(_csRemovedKey)),
    csRepos: _stringListOrNull(await get(_csReposKey)),
    nuvioRepos: _stringList(await get(_nuvioReposKey)),
    nuvioEnabled: _bool(await get(_nuvioEnabledKey)) ?? true,
    nuvioTmdb: _string(await get(_nuvioTmdbKey)),
    stremio: _stringList(await get(_stremioKey)),
  );
  if (failure case (final error, final stack) when hasAnswered) {
    Error.throwWithStackTrace(error, stack);
  }
  final parsed = await _parseInIsolate(raw, support.path);

  final settingsRaw = <String, String>{};
  for (final id in parsed.scraperIds) {
    final value = _string(await prefs.get('$_nuvioSettingsPrefix$id'));
    if (value != null) settingsRaw[id] = value;
  }
  final settings = settingsRaw.isEmpty
      ? const <String, String>{}
      : await _decodeSettingsInIsolate(settingsRaw);

  final n = parsed.nuvio;
  return LegacyExtensionState(
    skyStream: parsed.skyStream,
    cloudStream: parsed.cloudStream,
    nuvio: LegacyNuvioState(
      enabled: n.enabled,
      tmdbApiKey: n.tmdbApiKey,
      repositories: n.repositories,
      scraperSettings: settings,
    ),
    stremio: parsed.stremio,
    passedOver: parsed.passedOver.ids,
    passedOverFor: parsed.passedOver.reasons,
    areKeysUnread: failure != null,
    isListUnread: parsed.passedOver.isListUnread,
  );
}

bool? _bool(Object? v) => v is bool ? v : null;
String? _string(Object? v) => v is String ? v : null;
List<String> _stringList(Object? v) => v is List
    ? [
        for (final e in v)
          if (e is String) e,
      ]
    : const [];
List<String>? _stringListOrNull(Object? v) => v is List ? _stringList(v) : null;

/// The key values, all of them sendable.
class _Raw {
  _Raw({
    required this.repoUrls,
    required this.collections,
    required this.removedRepoUrls,
    required this.seenPlugins,
    required this.csEnabled,
    required this.csHome,
    required this.csRemoved,
    required this.csRepos,
    required this.nuvioRepos,
    required this.nuvioEnabled,
    required this.nuvioTmdb,
    required this.stremio,
  });

  final List<String> repoUrls;
  final String? collections;
  final List<String> removedRepoUrls;
  final String? seenPlugins;
  final bool csEnabled;
  final String? csHome;
  final List<String> csRemoved;
  final List<String>? csRepos;
  final List<String> nuvioRepos;
  final bool nuvioEnabled;
  final String? nuvioTmdb;
  final List<String> stremio;
}

class _Parsed {
  _Parsed(
    this.skyStream,
    this.cloudStream,
    this.nuvio,
    this.stremio,
    this.scraperIds,
    this.passedOver,
  );

  final LegacySkyStreamState skyStream;
  final LegacyCloudStreamState cloudStream;
  final LegacyNuvioState nuvio;
  final LegacyStremioState stremio;
  final List<String> scraperIds;
  final _PassedOver passedOver;
}

/// What the reading of the folders leaves out, and why.
class _PassedOver {
  final List<ExtensionId?> ids = [];
  final Map<String, int> reasons = {};
  bool isListUnread = false;

  void add(ExtensionId? id, String reason) {
    ids.add(id);
    reasons.update(reason, (count) => count + 1, ifAbsent: () => 1);
  }
}

const String _damagedRecord = 'a plugin whose record does not read';
const String _refusedFolder = 'a plugin whose folder can not be read';
const String _fileGone =
    'a CloudStream extension whose file is gone or can not be read';
const String _damagedEntry =
    'a CloudStream extension whose entry does not read';

/// A top-level function, so that the closure holds [raw] and [path] and
/// nothing else is sent with it.
Future<_Parsed> _parseInIsolate(_Raw raw, String path) => Isolate.run(
  () => _parseAll(raw, path),
  debugName: 'legacy_extension_state',
);

Future<Map<String, String>> _decodeSettingsInIsolate(
  Map<String, String> settings,
) => Isolate.run(
  () => _decodeSettings(settings),
  debugName: 'legacy_nuvio_settings',
);

Map<String, String> _decodeSettings(Map<String, String> settings) {
  final out = <String, String>{};
  for (final e in settings.entries) {
    final decoded = _tryDecode(e.value);
    if (decoded is Map && decoded.isNotEmpty) out[e.key] = e.value;
  }
  return out;
}

Object? _tryDecode(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

bool _blank(String s) => s.trim().isEmpty;

List<String> _addresses(List<String> list) => [
  for (final s in list)
    if (!_blank(s)) s,
];

/// As v2's `_readUrlMap` reads it, with blank addresses left out.
Map<String, List<String>> _readUrlMap(String? raw) {
  if (raw == null) return {};
  final decoded = _tryDecode(raw);
  if (decoded is! Map) return {};
  return {
    for (final e in decoded.entries)
      if (e.value is List && !_blank('${e.key}'))
        '${e.key}': _addresses(_stringList(e.value)),
  };
}

Future<_Parsed> _parseAll(_Raw raw, String supportPath) async {
  final nuvio = _readNuvio(raw);
  final root = p.join(supportPath, 'extensions', 'cloudstream');
  final passedOver = _PassedOver();
  return _Parsed(
    LegacySkyStreamState(
      repositories: _addresses(raw.repoUrls),
      removedRepositories: _addresses(raw.removedRepoUrls),
      collections: _readUrlMap(raw.collections),
      seenPackages: _readUrlMap(raw.seenPlugins),
      plugins: await _readPluginFolders(
        p.join(supportPath, 'extensions', 'plugin'),
        passedOver,
      ),
    ),
    await _readCloudStream(raw, root, passedOver),
    nuvio.state,
    LegacyStremioState(addons: _readStremio(raw.stremio)),
    nuvio.scraperIds,
    passedOver,
  );
}

// ---------------------------------------------------------------- SkyStream

/// The plugins in the folders of [dir]. One whose record doesn't read is added to
/// [passedOver]; a folder without any record never was a plugin to v2.
Future<List<LegacySkyStreamPlugin>> _readPluginFolders(
  String dir,
  _PassedOver passedOver,
) async {
  final plugins = <LegacySkyStreamPlugin>[];
  final List<FileSystemEntity> children;
  try {
    children = await Directory(dir).list().toList();
  } on PathNotFoundException {
    return plugins;
  } on FileSystemException {
    passedOver.isListUnread = true;
    return plugins;
  }
  for (final entity in children) {
    if (entity is! Directory) continue;
    final name = p.basename(entity.path);
    if (name.startsWith('.tmp-install-')) continue;
    var reason = _damagedRecord;
    try {
      final file = await _recordIn(entity);
      if (file == null) continue;
      if (await _readPlugin(file) case final plugin?) {
        plugins.add(plugin);
        continue;
      }
    } on FileSystemException catch (error) {
      // Text that isn't UTF-8 says so without a word of the system's.
      if (error.osError != null) reason = _refusedFolder;
    }
    passedOver.add(ExtensionIds.skyStream(name), reason);
  }
  plugins.sort((a, b) => a.packageName.compareTo(b.packageName));
  return plugins;
}

const String _metaFile = 'meta.json';

/// The record of the plugin in [dir], or null for a folder that has none. It
/// fails for a folder that the system refuses: `exists` says no there too.
Future<File?> _recordIn(Directory dir) async {
  const names = [_metaFile, 'plugin.json'];
  for (final name in names) {
    final file = File(p.join(dir.path, name));
    if (await file.exists()) return file;
  }
  final listed = {
    await for (final entity in dir.list())
      if (entity is! Directory) p.basename(entity.path),
  };
  for (final name in names) {
    if (listed.contains(name)) return File(p.join(dir.path, name));
  }
  return null;
}

/// What the record [file] says, or null when it doesn't read. It fails when the
/// system refuses it.
Future<LegacySkyStreamPlugin?> _readPlugin(File file) async {
  final String text;
  final Object? json;
  try {
    text = await file.readAsString();
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map) return null;
  final packageName = json['packageName'];
  if (packageName is! String || packageName.isEmpty) return null;
  final version = json['version'] ?? 1;
  if (version is! int) return null;
  final name = json['name'];
  final from = json['repositoryUrl'];
  return LegacySkyStreamPlugin(
    packageName: packageName,
    name: name is String ? name : null,
    version: version,
    // v2 sets it to null for a folder with only plugin.json: it is not the
    // plugin's to say.
    repositoryUrl: p.basename(file.path) == _metaFile && from is String
        ? from
        : null,
    detailsJson: text,
  );
}

// ---------------------------------------------------------------- CloudStream

Future<LegacyCloudStreamState> _readCloudStream(
  _Raw raw,
  String root,
  _PassedOver passedOver,
) async {
  Future<Object?> listIn(String name) async {
    try {
      final json = await _readJsonFile(p.join(root, name));
      if (json is List?) return json;
    } on Object {
      // Below.
    }
    passedOver.isListUnread = true;
    return null;
  }

  var repositories = <LegacyCloudStreamRepository>[];
  final fromKey = raw.csRepos;
  if (fromKey != null) {
    repositories = _each([
      for (final e in fromKey) _tryDecode(e),
    ], _readCsRepository);
  }
  if (repositories.isEmpty) {
    repositories = _each(await listIn('repositories.json'), _readCsRepository);
  }
  final plugins = <LegacyCloudStreamPlugin>[];
  final json = await listIn('installed.json');
  final entries = _each(json, (json) => _readCsInstalled(json, root));
  for (final (:plugin, :path) in entries) {
    if (!_isPartial(path) && await _exists(File(path))) {
      plugins.add(plugin);
    } else {
      passedOver.add(
        ExtensionIds.cloudStream(plugin.repositoryUrl, plugin.internalName),
        _fileGone,
      );
    }
  }
  final unread = (json is List ? json.length : 0) - entries.length;
  for (var i = 0; i < unread; i++) {
    passedOver.add(null, _damagedEntry);
  }
  return LegacyCloudStreamState(
    enabled: raw.csEnabled,
    homeProvider: raw.csHome,
    removedRepositories: _addresses(raw.csRemoved),
    repositories: repositories,
    plugins: plugins,
  );
}

Future<bool> _exists(FileSystemEntity e) async {
  try {
    return await e.exists();
  } on FileSystemException {
    return false;
  }
}

/// What the file at [path] holds, or null when there is none. It fails when it
/// is there and doesn't read.
Future<Object?> _readJsonFile(String path) async {
  try {
    return jsonDecode(await File(path).readAsString());
  } on PathNotFoundException {
    return null;
  }
}

/// As v2's `_each`: an entry that is not an object, or does not read, is
/// skipped.
List<T> _each<T>(Object? list, T Function(Map<String, dynamic> json) read) {
  final out = <T>[];
  for (final entry in list is List ? list : const <Object?>[]) {
    if (entry is! Map) continue;
    try {
      out.add(read(Map<String, dynamic>.from(entry)));
    } on Object {
      continue;
    }
  }
  return out;
}

/// `CsPluginInfo.fromJson`, as a map in its `toJson` shape.
Map<String, dynamic> _csInfo(Map<String, dynamic> json) => {
  'internalName': json['internalName'] as String? ?? json['name'] as String,
  'name': json['name'] as String? ?? json['internalName'] as String,
  'url': json['url'] as String,
  'version': (json['version'] as num?)?.toInt() ?? 0,
  'status': (json['status'] as num?)?.toInt() ?? 1,
  'authors': [...?(json['authors'] as List?)?.whereType<String>()],
  'description': json['description'] as String?,
  'tvTypes': [...?(json['tvTypes'] as List?)?.whereType<String>()],
  'language': json['language'] as String?,
  'iconUrl': (json['iconUrl'] as String?)?.replaceAll('%size%', '128'),
  'fileSize': (json['fileSize'] as num?)?.toInt(),
};

LegacyCloudStreamRepository _readCsRepository(Map<String, dynamic> json) {
  final url = json['url'] as String;
  if (_blank(url)) throw const FormatException('no url');
  final name = json['name'] as String?;
  // v2's casts, kept so that an entry v2 would skip is skipped.
  json['description'] as String?;
  json['iconUrl'] as String?;
  for (final p in (json['plugins'] as List?) ?? const []) {
    if (p is Map) _csInfo(Map<String, dynamic>.from(p));
  }
  return LegacyCloudStreamRepository(
    url: url,
    name: name,
    listingJson: jsonEncode(json),
  );
}

({LegacyCloudStreamPlugin plugin, String path}) _readCsInstalled(
  Map<String, dynamic> json,
  String root,
) {
  final repositoryUrl = json['repositoryUrl'] as String;
  final info = _csInfo(Map<String, dynamic>.from(json['info'] as Map));
  final path = _csResolve(json, root);
  final providers = <Map<String, dynamic>>[
    for (final p in (json['providers'] as List?) ?? const [])
      if (p is Map) _csProvider(Map<String, dynamic>.from(p)),
  ];
  final extractors = (json['extractors'] as num?)?.toInt() ?? 0;
  final loadError = json['loadError'] as String?;
  final loadErrorVersion = json['loadErrorVersion'] as String?;
  final hasSettings = json['hasSettings'] as bool?;
  final normalizedRoot = root.replaceAll('\\', '/');
  final slashed = path.replaceAll('\\', '/');
  final base = '$normalizedRoot/';
  return (
    plugin: LegacyCloudStreamPlugin(
      repositoryUrl: repositoryUrl,
      internalName: info['internalName'] as String,
      name: info['name'] as String,
      version: info['version'] as int,
      detailsJson: jsonEncode({
        'info': info,
        'repositoryUrl': repositoryUrl,
        'file': slashed.startsWith(base)
            ? slashed.substring(base.length)
            : slashed,
        'providers': providers,
        'extractors': extractors,
        'hasSettings': hasSettings,
      }),
      loadError: loadError,
      loadErrorVersion: loadErrorVersion,
    ),
    path: path,
  );
}

Map<String, dynamic> _csProvider(Map<String, dynamic> json) => {
  'name': json['name'] as String,
  'mainUrl': json['mainUrl'] as String? ?? '',
  'lang': json['lang'] as String?,
  'types': [...?(json['types'] as List?)?.whereType<String>()],
  'hasMainPage': json['hasMainPage'] as bool? ?? false,
  'sections': [...?(json['sections'] as List?)?.whereType<String>()],
};

/// Where an `installed.json` entry's file is, as v2's `_resolve` says.
String _csResolve(Map<String, dynamic> json, String root) {
  final r = root.replaceAll('\\', '/');
  final file = json['file'] as String?;
  final String path;
  if (file != null) {
    path = file.startsWith('/') || file.contains(':') ? file : '$r/$file';
  } else {
    final legacy = (json['filePath'] as String).replaceAll('\\', '/');
    const marker = '/extensions/cloudstream/';
    final at = legacy.indexOf(marker);
    path = at < 0 ? legacy : '$r/${legacy.substring(at + marker.length)}';
  }
  return path;
}

/// Whether [path] names a partial download or a temporary. Such a path reads
/// as a missing file and is never looked at.
bool _isPartial(String path) => path.endsWith('.part') || path.endsWith('.tmp');

// ---------------------------------------------------------------- Nuvio

DateTime? _time(Object? v) => DateTime.tryParse(v is String ? v : '')?.toUtc();

/// As v2's `_stringList`: the items that are text, trimmed, blanks dropped.
List<String> _v2StringList(Object? raw) => [
  if (raw is List)
    for (final e in raw)
      if (e is String && e.trim().isNotEmpty) e.trim(),
];

({LegacyNuvioState state, List<String> scraperIds}) _readNuvio(_Raw raw) {
  final repos = <LegacyNuvioRepository>[];
  final ids = <String>{};
  for (final entry in raw.nuvioRepos) {
    final json = _tryDecode(entry);
    if (json is! Map) continue;
    final url = json['manifestUrl'];
    if (url is! String || _blank(url)) continue;
    final manifest = json['manifest'];
    final disabled = _v2StringList(json['disabled']);
    final overrides = _v2StringList(json['enabledOverrides']);
    if (manifest is Map && manifest['scrapers'] is List) {
      for (final s in manifest['scrapers'] as List) {
        final id = s is Map ? s['id'] : null;
        if (id is String && id.isNotEmpty) ids.add(id);
      }
    }
    ids
      ..addAll(disabled)
      ..addAll(overrides);
    repos.add(
      LegacyNuvioRepository(
        manifestUrl: url,
        addedAt: _time(json['addedAt']),
        lastCheckedAt: _time(json['lastCheckedAt']),
        lastUpdatedAt: _time(json['lastUpdatedAt']),
        manifestJson: manifest is Map ? jsonEncode(manifest) : null,
        disabled: disabled,
        enabledOverrides: overrides,
      ),
    );
  }
  final tmdb = raw.nuvioTmdb;
  return (
    state: LegacyNuvioState(
      enabled: raw.nuvioEnabled,
      tmdbApiKey: tmdb == null || tmdb.isEmpty ? null : tmdb,
      repositories: repos,
      scraperSettings: const {},
    ),
    scraperIds: ids.toList(),
  );
}

// ---------------------------------------------------------------- Stremio

List<LegacyStremioAddon> _readStremio(List<String> entries) {
  final out = <LegacyStremioAddon>[];
  for (final entry in entries) {
    final json = _tryDecode(entry);
    if (json is! Map) continue;
    final url = json['manifestUrl'];
    if (url is! String || _blank(url)) continue;
    final manifest = json['manifest'];
    final enabled = json['enabled'];
    out.add(
      LegacyStremioAddon(
        manifestUrl: url,
        enabled: enabled is bool ? enabled : true,
        addedAt: _time(json['addedAt']),
        manifestJson: manifest is Map ? jsonEncode(manifest) : null,
      ),
    );
  }
  return out;
}
