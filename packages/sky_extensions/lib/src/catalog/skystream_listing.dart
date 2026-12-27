/// SkyStream's repositories and collections as v2 read them (plan 2H-6,
/// Ruling 2H-17): v2's address rules (`RepositoryService._resolve`, without
/// its requests), its GitHub proxy (`_normalizeUrl`), its repository
/// validation, its package-name rule, the listing's entries read tolerantly,
/// and the listing codec.
///
/// **The listing a row stores** is
/// `{"manifest": {…as served…}, "lists": [{"url", "etag", "plugins": […entries
/// as served…]}]}` for a repository and `{"manifest": {…}}` for a collection;
/// a collection 2C imported stores the JSON array of the addresses it listed,
/// which is read alike. Each plugin list keeps its own etag. Where the row's
/// address leads to another, as a short code does, `"leadsTo"` stands beside the
/// manifest ([SkyStreamListing.leadsTo]).
///
/// **Every build or encode runs on a worker, whatever its size** (the
/// construction rule, the final review's Stage 3): a repository's listing,
/// a collection's, and an installed row's details given a new address are
/// each built in an `Isolate.run`, `skystream listing`, since `jsonEncode`
/// can write what it reads several times longer (`1e20` as
/// `100000000000000000000.0`). A fetched manifest is decoded again inside
/// its listing's build, never re-encoded beforehand. A read that only
/// decodes, a manifest, one stored listing or the installed rows' details,
/// keeps the 16 KiB rule: in place under it, on that worker at or over it.
/// Every search of fetched text here is a linear scan.
///
/// **A plugin list is never one tree** (plan 6C-1): a build and a read go
/// through its text (`catalog_json_text.dart`) and decode one entry at a
/// time. The builds are in `skystream_build.dart`.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show addressKeyOf, ExtensionId, ExtensionSystem, publicHostOf;
import 'package:sky_data/sky_data.dart'
    show ExtensionRepository, isRemovedAddress;

import '../js/ports.dart' show kExtensionHttpHeadBytes;
import '../model/answer_shape.dart';
import '../runtime/extension_worker.dart';
import 'catalog_build_gate.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart' show kCatalogListingFetchMaxBytes;
import 'catalog_json_text.dart';
import 'catalog_stored_listing.dart';

part 'skystream_build.dart';

/// The name of the isolate the last listing, manifest or plugin list was
/// read or built on, for tests: `skystream listing` when it was a worker.
@visibleForTesting
String? debugSkyStreamListingReadOn;

/// The worker every build, and every large read, here runs on.
const String _worker = 'skystream listing';

/// Where a listing has [SkyStreamListing.leadsTo].
const String _leadsTo = 'leadsTo';

/// v2's `_normalizeUrl`: [stored], an address to fetch, rewritten from raw
/// GitHub to jsDelivr when the person's [githubProxy] switch is on, by v2's
/// pattern `^https://raw\.githubusercontent\.com/([A-Za-z0-9-]+)/([A-Za-z0-9_.-]+)/(.*)$`
/// read as a scan. Anything the pattern does not match is fetched as it is.
String skyStreamFetchAddress(String stored, {required bool githubProxy}) {
  if (!githubProxy || !stored.contains('raw.githubusercontent.com')) {
    return stored;
  }
  const prefix = 'https://raw.githubusercontent.com/';
  if (!stored.startsWith(prefix)) return stored;
  final n = stored.length;
  var i = prefix.length;
  final userStart = i;
  while (i < n && _isUserUnit(stored.codeUnitAt(i))) {
    i++;
  }
  if (i == userStart || i >= n || stored.codeUnitAt(i) != 0x2F) return stored;
  final user = stored.substring(userStart, i);
  final repoStart = ++i;
  while (i < n && _isRepoUnit(stored.codeUnitAt(i))) {
    i++;
  }
  if (i == repoStart || i >= n || stored.codeUnitAt(i) != 0x2F) return stored;
  final repo = stored.substring(repoStart, i);
  final path = stored.substring(i + 1);
  // `(.*)$` reads no line terminator.
  if (_holdsLineTerminator(path)) return stored;
  return 'https://cdn.jsdelivr.net/gh/$user/$repo@$path';
}

/// What says that two addresses lead to one file: the same text for every
/// spelling of [address] ([addressKeyOf]), and for the ways in which GitHub
/// itself writes a branch's file, on `raw.githubusercontent.com` and under
/// `github.com/…/raw/`, with and without `refs/heads/`. It is no address to
/// fetch.
String skyStreamFileKeyOf(String address) {
  final key = addressKeyOf(address);
  final uri = Uri.tryParse(key);
  if (uri == null) return key;
  const files = 'raw.githubusercontent.com';
  // '', the user, the repository, and what is under it.
  final parts = uri.path.split('/');
  if (uri.host == 'github.com' && parts.length > 5 && parts[3] == 'raw') {
    parts.removeAt(3);
  } else if (uri.host != files) {
    return key;
  }
  if (parts.length > 6 && parts[3] == 'refs' && parts[4] == 'heads') {
    parts.removeRange(3, 5);
  }
  return uri.replace(host: files, path: parts.join('/')).toString();
}

/// v2's validation of a repository's manifest (`fetchRepository`), typed: it
/// needs a `name`, a `packageName` or an `id`, and a non-empty `pluginLists`
/// or `repos`, never both. A field v2 read as text (`name`, `packageName`,
/// `description`, `iconUrl`), as a whole number (`manifestVersion`) or as a
/// list (`pluginLists`, `repos`) that is something else is refused too, as
/// v2's `ExtensionRepository.fromJson` failed on it (Ruling 2H-39). Anything
/// else is [CatalogNotARepository], named by [storedAddress]'s host, never
/// its path.
///
/// `declaredIds` holds the `packageName` and the `id` the manifest declares,
/// when they are text, and v2's hash of [storedAddress]
/// ([skyStreamAddressHash]): every id the repository is known by (Ruling
/// 2H-5). A list's entries are read as v2 read them, each as its text, and
/// `pluginLists` keeps the first of each address, in order, as CloudStream's
/// parser does (Rulings 2H-55 I1 and 2H-76): a list named twice is fetched
/// once. A `name` that is null is `Unknown Repository`, as v2 named it.
({
  String name,
  Set<String> declaredIds,
  List<String> pluginLists,
  List<String> repos,
})
parseSkyStreamRepository(Object? json, {required String storedAddress}) {
  // One that has a repository's fields, and something else in them, is damaged.
  Never refuse(String why, [CatalogFaultCode code = CatalogFaultCode.broken]) =>
      throw CatalogNotARepository(
        system: ExtensionSystem.skystream,
        subject: skyStreamLabelOf(storedAddress),
        cause: why,
        code: code,
      );
  if (json is! Map<String, Object?>) {
    refuse('it is not a JSON object', CatalogFaultCode.notARepository);
  }
  final lists = json['pluginLists'];
  final repos = json['repos'];
  if (lists != null && lists is! List) refuse('its pluginLists is not a list');
  if (repos != null && repos is! List) refuse('its repos is not a list');
  final hasLists = lists is List && lists.isNotEmpty;
  final hasRepos = repos is List && repos.isNotEmpty;
  final hasNames =
      json.containsKey('name') &&
      (json.containsKey('id') || json.containsKey('packageName'));
  if (!hasNames || (!hasLists && !hasRepos)) {
    refuse(
      'it needs a name, an id or packageName, and its plugin lists or '
      'repositories',
      // Another system's document has some of these fields, and not all.
      hasNames && (lists != null || repos != null)
          ? CatalogFaultCode.emptyList
          : CatalogFaultCode.notARepository,
    );
  }
  if (hasLists && hasRepos) {
    refuse('it lists both plugin lists and repositories');
  }
  final name = json['name'];
  if (name != null && name is! String) refuse('its name is not text');
  final packageName = json['packageName'];
  if (packageName != null && packageName is! String) {
    refuse('its packageName is not text');
  }
  final description = json['description'];
  if (description != null && description is! String) {
    refuse('its description is not text');
  }
  final iconUrl = json['iconUrl'];
  if (iconUrl != null && iconUrl is! String) refuse('its iconUrl is not text');
  final manifestVersion = json['manifestVersion'];
  if (manifestVersion != null && manifestVersion is! int) {
    refuse('its manifestVersion is not a whole number');
  }
  final id = json['id'];
  final named = <String>{};
  return (
    name: name as String? ?? 'Unknown Repository',
    declaredIds: {
      skyStreamAddressHash(storedAddress),
      if (packageName is String) packageName,
      if (id is String) id,
    },
    pluginLists: [
      if (lists is List)
        for (final entry in lists)
          if (named.add('$entry')) '$entry',
    ],
    repos: [
      if (repos is List)
        for (final entry in repos) '$entry',
    ],
  );
}

/// The id an install records for the repository whose [manifest] it came
/// from (Ruling 2H-2): the `packageName` it declares, else its `id`, else
/// v2's hash of its [storedAddress].
String _recordedIdOf(Map<String, Object?> manifest, String storedAddress) {
  final packageName = manifest['packageName'];
  if (packageName is String) return packageName;
  final id = manifest['id'];
  if (id is String) return id;
  return skyStreamAddressHash(storedAddress);
}

/// v2's id of a repository that declares none of its own
/// (`ExtensionRepository.packageName`): the first 10 hex characters of
/// sha256 of [storedAddress]'s UTF-8 bytes, the address as stored.
String skyStreamAddressHash(String storedAddress) =>
    sha256.convert(utf8.encode(storedAddress)).toString().substring(0, 10);

/// What v2's address rules make of a stored or typed address.
sealed class SkyStreamAddress {
  const SkyStreamAddress();
}

/// An address to fetch: an http(s) one, as typed or completed. One on a
/// shortener is followed one hop before it is fetched.
final class SkyStreamDirectAddress extends SkyStreamAddress {
  const SkyStreamDirectAddress(this.url);

  final String url;
}

/// A code, to look up at each of [shortLinks] in turn.
final class SkyStreamCodeAddress extends SkyStreamAddress {
  const SkyStreamCodeAddress(this.shortLinks);

  final List<String> shortLinks;
}

/// Neither: nothing v2 would look up, and why.
final class SkyStreamRefusedAddress extends SkyStreamAddress {
  const SkyStreamRefusedAddress(this.why, this.code);

  final String why;

  /// [why] as data: nothing was typed, or neither an address nor a code.
  final CatalogFaultCode code;
}

/// The shorteners a code is looked up at, whose links are followed one hop.
const Set<String> skyStreamShorteners = {'cutt.ly', 'py.md'};

/// v2's `_resolve`, without its requests, each pattern a scan: [input],
/// trimmed,
/// - starting `http://` or `https://` (in that case) is fetched as it is;
/// - `scheme://rest` (`^[a-zA-Z][a-zA-Z0-9+.-]*://(.+)$`) is
///   `https://rest`;
/// - holding a `/`, or starting like a host (`^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+`),
///   gets `https://`;
/// - a code (`^[a-zA-Z0-9!_-]+$`) is looked up at `cutt.ly/sky-<code>`,
///   `cutt.ly/sky-<lower>`, `cutt.ly/<code>` and `cutt.ly/<lower>`, each
///   spelling once, in that order;
/// - anything else, an empty text too, is refused.
SkyStreamAddress skyStreamAddressOf(String input) {
  final text = input.trim();
  if (text.isEmpty) {
    return const SkyStreamRefusedAddress(
      'enter a repository address or code',
      CatalogFaultCode.empty,
    );
  }
  if (text.startsWith('http://') || text.startsWith('https://')) {
    return SkyStreamDirectAddress(text);
  }
  final rest = _customSchemeRest(text);
  if (rest != null) return SkyStreamDirectAddress('https://$rest');
  if (text.contains('/') || _startsLikeHost(text)) {
    return SkyStreamDirectAddress('https://$text');
  }
  if (_isCode(text)) {
    final lower = text.toLowerCase();
    return SkyStreamCodeAddress(
      <String>{
        'https://cutt.ly/sky-$text',
        'https://cutt.ly/sky-$lower',
        'https://cutt.ly/$text',
        'https://cutt.ly/$lower',
      }.toList(),
    );
  }
  return const SkyStreamRefusedAddress(
    'it is neither an address nor a code',
    CatalogFaultCode.badAddress,
  );
}

/// A label for the address [stored], safe to log and to keep: the host the
/// address rules would fetch first ([skyStreamAddressOf]), a code's
/// shortener's for a code, and `skystream` alone for an address the rules
/// refuse. Never a path, which can hold a key.
String skyStreamLabelOf(String stored) {
  final address = switch (skyStreamAddressOf(stored)) {
    SkyStreamDirectAddress(:final url) => url,
    SkyStreamCodeAddress(:final shortLinks) => shortLinks.first,
    SkyStreamRefusedAddress() => null,
  };
  return address == null
      ? ExtensionSystem.skystream.name
      : ExtensionId(ExtensionSystem.skystream, address).label;
}

/// A label for [address], any address a manifest or a list gives, safe to
/// log and to keep (Ruling 2H-44 (a)): `skystream:<host>`, its host alone,
/// or `skystream` when no host parses. A schemeless `host/path` is read as
/// v2's address rules read it, over https. Never a path or a query, which
/// can hold a key.
String skyStreamHostLabelOf(String address) {
  final text = address.trim();
  var url = Uri.tryParse(text);
  if (url == null || !url.hasAuthority) {
    url = text.contains('/') || _startsLikeHost(text)
        ? Uri.tryParse('https://$text')
        : null;
  }
  final host = url?.host ?? '';
  const system = ExtensionSystem.skystream;
  return host.isEmpty ? system.name : '${system.name}:${publicHostOf(host)}';
}

/// The part after `scheme://` in [text] when it is a custom scheme's share
/// link, else null.
String? _customSchemeRest(String text) {
  if (!_isLetter(text.codeUnitAt(0))) return null;
  var i = 1;
  while (i < text.length && _isSchemeUnit(text.codeUnitAt(i))) {
    i++;
  }
  if (!text.startsWith('://', i)) return null;
  final rest = text.substring(i + 3);
  if (rest.isEmpty || _holdsLineTerminator(rest)) return null;
  return rest;
}

/// v2's `isSafePluginPackageName`: `^[A-Za-z0-9][A-Za-z0-9._-]*$`, as a
/// scan. Such a name is one folder under the plugin root, never `.` or `..`,
/// a hidden one or a path. It has no length cap.
///
/// **The install rule, and install's alone,** as v2 applied it at install
/// only: a listing's entries and an archive's `plugin.json` take it from
/// here, its one copy. Reading and deleting an installed plugin's folder take
/// the read/delete rule instead (`resolvePluginPathWithin`, Ruling 2H-37),
/// which keeps a plugin already on disk working whatever its name.
bool isSkyStreamPackageName(String name) {
  if (name.isEmpty || !_isAlphanumeric(name.codeUnitAt(0))) return false;
  for (var i = 1; i < name.length; i++) {
    final unit = name.codeUnitAt(i);
    if (!_isAlphanumeric(unit) &&
        unit != 0x2E &&
        unit != 0x5F &&
        unit != 0x2D) {
      return false;
    }
  }
  return true;
}

/// Whether [text] starts with a label, a dot and another label of
/// `[a-zA-Z0-9-]`.
bool _startsLikeHost(String text) {
  var i = 0;
  while (i < text.length && _isHostUnit(text.codeUnitAt(i))) {
    i++;
  }
  if (i == 0 || i + 1 >= text.length || text.codeUnitAt(i) != 0x2E) {
    return false;
  }
  return _isHostUnit(text.codeUnitAt(i + 1));
}

/// Whether [text] is a code: `[a-zA-Z0-9!_-]`, every unit.
bool _isCode(String text) {
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (!_isAlphanumeric(unit) &&
        unit != 0x21 &&
        unit != 0x5F &&
        unit != 0x2D) {
      return false;
    }
  }
  return true;
}

bool _isLetter(int unit) =>
    (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);

bool _isAlphanumeric(int unit) =>
    _isLetter(unit) || (unit >= 0x30 && unit <= 0x39);

bool _isSchemeUnit(int unit) =>
    _isAlphanumeric(unit) || unit == 0x2B || unit == 0x2E || unit == 0x2D;

bool _isHostUnit(int unit) => _isAlphanumeric(unit) || unit == 0x2D;

bool _isUserUnit(int unit) => _isAlphanumeric(unit) || unit == 0x2D;

bool _isRepoUnit(int unit) =>
    _isAlphanumeric(unit) || unit == 0x5F || unit == 0x2E || unit == 0x2D;

/// Whether [text] holds what JavaScript's `.` does not read: a line
/// terminator.
bool _holdsLineTerminator(String text) {
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x0A || unit == 0x0D || unit == 0x2028 || unit == 0x2029) {
      return true;
    }
  }
  return false;
}

/// One plugin a repository's list offers, as v2's listing entry read it.
@immutable
final class SkyStreamEntry {
  const SkyStreamEntry({
    required this.packageName,
    required this.name,
    required this.version,
    required this.url,
  });

  final String packageName;

  /// Its name, or `Unknown Plugin` when it gives none, as v2 named it.
  final String name;

  /// Its version, 1 when it gives none, as v2 read it.
  final int version;

  /// Where its archive is, as listed: empty when it gives none. Whatever
  /// else the entry says, its `repositoryUrl` above all, is not read.
  final String url;

  ExtensionId get id => ExtensionId(ExtensionSystem.skystream, packageName);
}

/// [plugins], a plugin list as served, read tolerantly: each object with a
/// text `packageName` that is a package name ([isSkyStreamPackageName]) and
/// a whole-number `version` (1 when absent) is an entry; any other is
/// dropped alone, where v2 dropped its whole list. Something that is no list
/// offers nothing. [plugins] is gone through once, so its elements can be
/// decoded as they are asked for.
List<SkyStreamEntry> readSkyStreamEntries(Object? plugins) => [
  if (plugins is Iterable<Object?>)
    for (final raw in plugins) ?_entryOf(raw),
];

/// The entry [raw], one element of a plugin list, is; null when it is none.
SkyStreamEntry? _entryOf(Object? raw) {
  if (raw is! Map) return null;
  final packageName = raw['packageName'];
  if (packageName is! String || !isSkyStreamPackageName(packageName)) {
    return null;
  }
  final version = raw['version'] ?? 1;
  if (version is! int) return null;
  final name = raw['name'];
  final url = raw['url'];
  return SkyStreamEntry(
    packageName: packageName,
    name: name is String ? name : 'Unknown Plugin',
    version: version,
    url: url is String ? url : '',
  );
}

/// One plugin list of a listing: its address, its etag and its entries.
@immutable
final class SkyStreamStoredList {
  const SkyStreamStoredList({
    required this.url,
    required this.etag,
    required this.entries,
    required this.length,
  });

  final String url;
  final String? etag;
  final List<SkyStreamEntry> entries;

  /// How long its plugins are in the listing's text, in `String.length`: what
  /// a build that keeps them holds. 0 when no list of them stands there.
  final int length;
}

/// One plugin list where it stands in a listing's text.
final class _StoredListText {
  const _StoredListText._(this.url, this.etag, this.plugins);

  /// The list the value at [span] of [text] is; null when it is no object
  /// with a text `url`.
  static _StoredListText? at(String text, JsonSpan span) {
    final members = jsonMembersIn(text, span);
    String? textAt(String name) => switch (members[name]) {
      final at? => switch (jsonDecodeAt(text, at)) {
        final String value => value,
        _ => null,
      },
      null => null,
    };
    final url = textAt('url');
    if (url == null) return null;
    final plugins = members['plugins'];
    return _StoredListText._(
      url,
      textAt('etag'),
      plugins != null && isJsonList(text, plugins) ? plugins : null,
    );
  }

  final String url;

  /// Its etag; null when it has none, or one that is no text.
  final String? etag;

  /// Its plugins; null when it has no list of them.
  final JsonSpan? plugins;

  /// What it says, from the [text] it stands in, its entries decoded one at a
  /// time.
  SkyStreamStoredList read(String text) => SkyStreamStoredList(
    url: url,
    etag: etag,
    entries: switch (plugins) {
      final span? => readSkyStreamEntries(
        jsonElementsIn(text, span).map((entry) => jsonDecodeAt(text, entry)),
      ),
      null => const [],
    },
    length: _lengthOf(plugins),
  );
}

/// How long the value at [span] is, in `String.length`; 0 for none.
int _lengthOf(JsonSpan? span) => span == null ? 0 : span.end - span.start;

/// A repository's or a collection's stored listing, read.
@immutable
final class SkyStreamListing {
  const SkyStreamListing({
    required this.name,
    required this.declaredIds,
    required this.recordedId,
    required this.hasManifest,
    required this.pluginLists,
    required this.repos,
    required this.lists,
    this.leadsTo,
    this.manifestLength = 0,
  });

  /// What it calls itself; null for an imported collection's addresses.
  final String? name;

  /// Every id it is known by: its hash always, and the ids its manifest
  /// declares.
  final Set<String> declaredIds;

  /// The id an install from it records: its `packageName`, else its `id`,
  /// else its hash.
  final String recordedId;

  /// Whether a manifest was read: only then does a 304 stand for it.
  final bool hasManifest;

  /// The plugin lists its manifest names.
  final List<String> pluginLists;

  /// The repositories a collection lists.
  final List<String> repos;

  /// Its plugin lists, as last fetched.
  final List<SkyStreamStoredList> lists;

  /// What stands for the address that the row's own led to when this was fetched,
  /// where that is another, as a short code's is (`removedKeyOf`): a repository
  /// that is removed is removed at both, and by then nobody may be able to look
  /// the code up. Null where it is the same, and for a listing of an older build,
  /// until its next check.
  final String? leadsTo;

  /// How long its manifest is in its text, in `String.length`: what a build
  /// that keeps it holds. 0 for a listing not read from its text.
  final int manifestLength;

  /// Every entry its lists offer.
  Iterable<SkyStreamEntry> get entries => lists.expand((list) => list.entries);

  /// The package names its lists offer.
  Set<String> get packages => {for (final entry in entries) entry.packageName};
}

/// [listing], the stored listing of the row of [kind] at [url], read; null
/// when there is none, or one that will not read, its manifest included. Its
/// lists are gone through as text, one entry decoded at a time.
SkyStreamListing? readSkyStreamListing(
  String? listing, {
  required String url,
  required String kind,
}) {
  if (listing == null) return null;
  final JsonSpan root;
  try {
    root = jsonValueIn(listing);
  } on FormatException {
    return null;
  }
  if (isJsonList(listing, root) && kind == ExtensionRepository.collectionKind) {
    final hash = skyStreamAddressHash(url);
    return SkyStreamListing(
      name: null,
      declaredIds: {hash},
      recordedId: hash,
      hasManifest: false,
      pluginLists: const [],
      repos: [
        for (final span in jsonElementsIn(listing, root))
          if (jsonDecodeAt(listing, span) case final String entry) entry,
      ],
      lists: const [],
    );
  }
  final members = jsonMembersIn(listing, root);
  final manifestAt = members['manifest'];
  if (manifestAt == null) return null;
  final manifest = jsonDecodeAt(listing, manifestAt);
  final ({
    String name,
    Set<String> declaredIds,
    List<String> pluginLists,
    List<String> repos,
  })
  parsed;
  try {
    parsed = parseSkyStreamRepository(manifest, storedAddress: url);
  } on CatalogNotARepository {
    return null;
  }
  return SkyStreamListing(
    name: parsed.name,
    declaredIds: parsed.declaredIds,
    recordedId: _recordedIdOf(manifest! as Map<String, Object?>, url),
    hasManifest: true,
    pluginLists: parsed.pluginLists,
    repos: parsed.repos,
    lists: [
      if (members['lists'] case final lists?)
        for (final span in jsonElementsIn(listing, lists))
          ?_StoredListText.at(listing, span)?.read(listing),
    ],
    leadsTo: switch (members[_leadsTo]) {
      final at? => switch (jsonDecodeAt(listing, at)) {
        final String stands when isRemovedAddress(stands) => stands,
        _ => null,
      },
      null => null,
    },
    manifestLength: _lengthOf(manifestAt),
  );
}

/// What an installed row's details (its `meta.json` as stored) say of where
/// it came from: the `repositoryId` it records (`Local`, as v2 read none,
/// when it records no text), and the `repositoryUrl` it records, when it
/// records one as text.
typedef SkyStreamDetails = ({String repositoryId, String? repositoryUrl});

/// One row's stored listing, [listing], read: in an `Isolate.run` when it is
/// 16 KiB or more, in place otherwise; null when it will not read. An action
/// reads the listings it needs one after another, so no more than one of them
/// is in memory as text, whatever they come to together (plan 6C-1).
///
/// The reading never throws: a listing that throws in it, such as one with a
/// list entry nested too deep to name, reads as none.
Future<SkyStreamListing?> readSkyStreamRow(
  String listing, {
  required String url,
  required String kind,
}) => _readOn(() => _listingOrNone(listing, url, kind), length: listing.length);

/// What each of [details], installed rows' details as stored, says of where
/// it came from: read in one `Isolate.run` when they come to 16 KiB or more
/// together, in place otherwise. Details that are no JSON object record none.
Future<List<SkyStreamDetails>> readSkyStreamDetails(
  List<String?> details,
) async {
  if (details.isEmpty) return const [];
  return _readOn(
    () => [for (final text in details) _detailsOf(text)],
    length: details.fold(0, (sum, text) => sum + (text?.length ?? 0)),
  );
}

/// [read], a read that only decodes, of [length] characters together: in
/// place under 16 KiB, on the worker at or over it.
Future<R> _readOn<R>(R Function() read, {required int length}) async {
  ({R read, String? isolate}) noted() =>
      (read: read(), isolate: Isolate.current.debugName);
  final answer = length >= kExtensionHttpHeadBytes
      ? await runExtensionWorker(noted, debugName: _worker)
      : noted();
  debugSkyStreamListingReadOn = answer.isolate;
  return answer.read;
}

SkyStreamListing? _listingOrNone(String listing, String url, String kind) {
  try {
    return readSkyStreamListing(listing, url: url, kind: kind);
  } on Object {
    return null;
  }
}

SkyStreamDetails _detailsOf(String? details) {
  const none = (repositoryId: 'Local', repositoryUrl: null);
  if (details == null) return none;
  final Object? decoded;
  try {
    decoded = jsonDecode(details);
  } on FormatException {
    return none;
  }
  if (decoded is! Map) return none;
  final id = decoded['repositoryId'];
  final url = decoded['repositoryUrl'];
  return (
    repositoryId: id is String ? id : 'Local',
    repositoryUrl: url is String ? url : null,
  );
}

/// [details], an installed row's details, with its `repositoryUrl` set to
/// [url] and everything else kept, re-encoded; null when they are not a JSON
/// object, or cannot be encoded again. On the worker, whatever their size:
/// they are an archive's, as fetched, or as 2C imported them. Its worker
/// never throws; a worker that cannot run throws.
Future<String?> withSkyStreamRepositoryUrl(String details, String? url) async {
  final moved = await runExtensionWorker(
    () => _withRepositoryUrl(details, url),
    debugName: _worker,
  );
  debugSkyStreamListingReadOn = moved.isolate;
  return moved.details;
}

({String? details, String? isolate}) _withRepositoryUrl(
  String details,
  String? url,
) {
  final isolate = Isolate.current.debugName;
  try {
    final decoded = jsonDecode(details);
    if (decoded is! Map<String, Object?>) {
      return (details: null, isolate: isolate);
    }
    return (
      details: jsonEncode({...decoded, 'repositoryUrl': url}),
      isolate: isolate,
    );
  } on Object {
    // Not JSON, or nested too deep to encode again.
    return (details: null, isolate: isolate);
  }
}

/// A repository's or a collection's manifest as fetched, read: what it says.
/// The manifest itself stays the bytes fetched, which its listing's build
/// decodes again.
@immutable
final class SkyStreamManifest {
  const SkyStreamManifest({
    required this.name,
    required this.declaredIds,
    required this.recordedId,
    required this.pluginLists,
    required this.repos,
  });

  final String name;
  final Set<String> declaredIds;
  final String recordedId;
  final List<String> pluginLists;
  final List<String> repos;
}

/// [body], the manifest the address stored as [storedAddress] answered,
/// decoded as UTF-8 (malformed bytes allowed, as v2's client read it),
/// parsed and validated ([parseSkyStreamRepository]): a decode-only read,
/// in one `Isolate.run` when it is 16 KiB or more, in place otherwise.
/// Nothing is encoded: [buildSkyStreamListing] and
/// [buildSkyStreamCollectionListing] encode the manifest, on their worker.
/// Answers the manifest, or why it is none, in words and as a code. The reading
/// never throws (Ruling 2H-38): what throws in it is a refusal naming the
/// throw's type. Only a worker that cannot run, or whose answer cannot come
/// back, throws, for the caller to type.
Future<({SkyStreamManifest? manifest, String? refusal, CatalogFaultCode? code})>
readSkyStreamManifest(Uint8List body, {required String storedAddress}) async {
  final read = body.length >= kExtensionHttpHeadBytes
      ? await runExtensionWorker(
          () => _readManifest(body, storedAddress),
          debugName: _worker,
        )
      : _readManifest(body, storedAddress);
  debugSkyStreamListingReadOn = read.isolate;
  return (manifest: read.manifest, refusal: read.refusal, code: read.code);
}

typedef _Manifest = ({
  SkyStreamManifest? manifest,
  String? refusal,
  CatalogFaultCode? code,
  String? isolate,
});

/// The worker. It never throws: a throw of anything but the refusals it
/// reads is a refusal naming its type.
_Manifest _readManifest(Uint8List body, String storedAddress) {
  final isolate = Isolate.current.debugName;
  try {
    return _readManifestOrThrow(body, storedAddress, isolate);
  } on Object catch (error) {
    return (
      manifest: null,
      refusal: catalogUnreadable(error),
      code: catalogCodeOfUnreadable(error),
      isolate: isolate,
    );
  }
}

_Manifest _readManifestOrThrow(
  Uint8List body,
  String storedAddress,
  String? isolate,
) {
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(body, allowMalformed: true));
  } on FormatException {
    return (
      manifest: null,
      refusal: 'the answer is not JSON',
      code: catalogCodeOfShape(answerShapeOf(body)),
      isolate: isolate,
    );
  }
  try {
    final parsed = parseSkyStreamRepository(json, storedAddress: storedAddress);
    return (
      manifest: SkyStreamManifest(
        name: parsed.name,
        declaredIds: parsed.declaredIds,
        recordedId: _recordedIdOf(json! as Map<String, Object?>, storedAddress),
        pluginLists: parsed.pluginLists,
        repos: parsed.repos,
      ),
      refusal: null,
      code: null,
      isolate: isolate,
    );
  } on CatalogNotARepository catch (error) {
    return (
      manifest: null,
      refusal: '${error.cause ?? 'it is not a repository'}',
      code: error.fault.code,
      isolate: isolate,
    );
  }
}
