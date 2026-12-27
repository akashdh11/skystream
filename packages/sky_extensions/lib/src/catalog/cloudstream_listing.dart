/// CloudStream's repositories as v2 read them (plan 2H-8, Rulings 2H-11 and
/// 2H-15): v2's address rules (`CloudStreamRepository.resolveUrl`), its
/// repository and plugin-list parsers split from their fetches
/// (`_fetchRepository`, `_parsePlugins`), and the listing codec.
///
/// **The listing a row stores** is v2's `CsRepository.toJson` shape, so a row
/// 2C imported reads alike, plus `listEtags`:
/// `{"url", "name", "description", "iconUrl", "plugins": […], "listEtags": {…}}`.
/// - Each plugin is v2's `CsPluginInfo.toJson`, read tolerantly, the list
///   sorted by name. In a listing this app wrote, each also names the plugin
///   list it came from (`pluginList`), so a list that fails keeps its own
///   plugins.
/// - `listEtags` names the repository's plugin lists, in order, each with its
///   etag (null for none). It is empty for a repository that is a plugin list
///   itself, and absent from a listing 2C imported, which records none: such
///   a listing is never fetched conditionally.
///
/// **Every build runs on a worker, whatever its size** (the construction
/// rule, the final review's Stage 3), and builds of listings go through the
/// app's one gate: a repository's document that is a bare list, whose listing
/// is built at once, and a check's listing. What a build writes can be many
/// times what it reads: each plugin is written again in v2's full shape. A
/// row's details are built on the worker too, a repository's other documents
/// read there. A read that only decodes a stored listing keeps the 16 KiB
/// rule: in place under it, on that worker, `cloudstream listing`, at or over
/// it. The reading never throws untyped: a worker's throw is a refusal naming
/// the throw's type. Every search of fetched text here is a linear scan.
///
/// **A list is gone through as text** (plan 6C-1): its plugins are decoded,
/// and encoded, one at a time.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, publicHostOf;

import '../js/ports.dart' show kExtensionHttpHeadBytes;
import '../model/answer_shape.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'catalog_build_gate.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart' show kCatalogListingFetchMaxBytes;
import 'catalog_json_text.dart';
import 'catalog_shortcodes.dart';
import 'catalog_stored_listing.dart';
import '../runtime/extension_worker.dart';

part 'cloudstream_build.dart';

/// The name of the isolate the last listing, document, plugin list or
/// details were read or built on, for tests: `cloudstream listing` when it
/// was a worker.
@visibleForTesting
String? debugCloudStreamListingReadOn;

/// The worker every build, and every large read, here runs on.
const String _worker = 'cloudstream listing';

const ExtensionSystem _cs = ExtensionSystem.cloudstream;

/// What a listing's plugin names its plugin list by.
const String _listKey = 'pluginList';

/// v2's `resolveUrl`: where the repository [input] names is, the address a
/// row stores (Ruling 2H-11). [input], trimmed:
/// - `cloudstreamrepo://<url>` or `https://cs.repo/<url>`, an optional `?`
///   after `cs.repo/`, is `<url>`, given `https://` when it has no `http(s)`
///   scheme;
/// - a code (`[a-zA-Z0-9!_-]`, every unit) is looked up through
///   [shortcodes] at `cutt.ly/<code>`, or at `py.md/<code>` for `!<code>`,
///   as typed, then lower-cased when that differs, at [priority] under
///   [scope], and is where it leads;
/// - anything else is itself, given `https://` when it has no `://`.
///
/// Every answer has `http://` upgraded to `https://` ([cloudStreamSecure]).
/// An empty input is [CatalogNotARepository]; a code's lookup fails with the
/// shortcodes' [CatalogError], made CloudStream's and named by the
/// shortener's label. A cancel of [scope] throws `ExtensionCancelled`.
Future<String> cloudStreamRepositoryAddress(
  String input,
  CatalogShortcodes shortcodes, {
  required CallPriority priority,
  required CallScope scope,
}) async {
  final text = input.trim();
  if (text.isEmpty) {
    throw const CatalogNotARepository(
      system: _cs,
      subject: 'cloudstream',
      cause: 'enter a repository address or shortcode',
      code: CatalogFaultCode.empty,
    );
  }
  final asked = cloudStreamAddressesOf(text);
  if (!_isCode(text)) return asked.single;
  try {
    final found = await shortcodes.find(
      asked,
      priority: priority,
      scope: scope,
    );
    return cloudStreamSecure(found.url);
  } on CatalogError catch (error) {
    throw _ours(error, cloudStreamLabelOf(asked.first));
  }
}

/// What [cloudStreamRepositoryAddress] asks for when it is given [input]: a
/// code's short links, in order, else the one address it leads to.
List<String> cloudStreamAddressesOf(String input) {
  final text = input.trim();
  final linked = _shareLinkTarget(text);
  if (linked != null) {
    return [
      cloudStreamSecure(
        linked.startsWith('http://') || linked.startsWith('https://')
            ? linked
            : 'https://$linked',
      ),
    ];
  }
  if (_isCode(text)) {
    String shortLink(String code) => code.startsWith('!')
        ? 'https://py.md/${code.substring(1)}'
        : 'https://cutt.ly/$code';
    final lower = text.toLowerCase();
    return [shortLink(text), if (lower != text) shortLink(lower)];
  }
  return [cloudStreamSecure(text.contains('://') ? text : 'https://$text')];
}

/// v2's `_secure`: [url] with `http://` upgraded to `https://`, as v2 stored
/// an address: what a row stores, whose ids hash it. A fetch upgrades any
/// case ([cloudStreamFetchAddress]).
String cloudStreamSecure(String url) =>
    url.startsWith('http://') ? 'https://${url.substring(7)}' : url;

/// [address] as a fetch sends it: over https when its scheme is http in any
/// case (`Uri.isScheme`), the rest of its text kept as it is (Ruling 2H-55
/// M4). A plugin is code the app runs, so repositories, lists and plugins
/// are fetched over https alone.
String cloudStreamFetchAddress(String address) {
  final url = Uri.tryParse(address);
  if (url == null || !url.isScheme('http')) return address;
  return 'https${address.substring(address.indexOf(':'))}';
}

/// A label for [address], any address a row stores or a repository gives,
/// safe to log and to keep: `cloudstream:<host>`, its host alone, or
/// `cloudstream` when no host parses. A schemeless `host/path` is read as
/// [cloudStreamRepositoryAddress] completes it, over https. Never a path or
/// a query, which can hold a key.
String cloudStreamLabelOf(String address) {
  final text = address.trim();
  var url = Uri.tryParse(text);
  if (url == null || !url.hasAuthority || url.host.isEmpty) {
    url = text.isEmpty ? null : Uri.tryParse('https://$text');
  }
  final host = url?.host ?? '';
  return host.isEmpty ? _cs.name : '${_cs.name}:${publicHostOf(host)}';
}

/// The address a share link [text] holds: what follows `cloudstreamrepo://`,
/// or `https://cs.repo/` and an optional `?`, as v2's
/// `^(cloudstreamrepo://|https://cs\.repo/\??)` reads it; null for any
/// other text.
String? _shareLinkTarget(String text) {
  const scheme = 'cloudstreamrepo://';
  const link = 'https://cs.repo/';
  if (text.startsWith(scheme)) return text.substring(scheme.length);
  if (!text.startsWith(link)) return null;
  final rest = text.substring(link.length);
  return rest.startsWith('?') ? rest.substring(1) : rest;
}

/// Whether [text] is one of CloudStream's own share links ([_shareLinkTarget]).
bool isCloudStreamShareLink(String text) => _shareLinkTarget(text) != null;

/// Whether [text] is a code: `[a-zA-Z0-9!_-]`, every unit.
bool _isCode(String text) {
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    final letter =
        (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);
    final digit = unit >= 0x30 && unit <= 0x39;
    if (!letter && !digit && unit != 0x21 && unit != 0x5F && unit != 0x2D) {
      return false;
    }
  }
  return true;
}

/// [error], a shortcode lookup's (SkyStream's), as CloudStream's: the same
/// kind, cause and fault, named by [subject], the shortener's label; a bot
/// check keeps the host it stands on, which the person opens.
CatalogError _ours(CatalogError error, String subject) => switch (error) {
  CatalogNotARepository(:final cause, :final fault) => CatalogNotARepository(
    system: _cs,
    subject: subject,
    cause: cause,
    code: fault.code,
    number: fault.number,
    host: fault.host,
  ),
  CatalogUnreachable(:final cause, :final fault) => CatalogUnreachable(
    system: _cs,
    subject: subject,
    cause: cause,
    code: fault.code,
    number: fault.number,
    host: fault.host,
  ),
  CatalogNeedsPerson(:final hostToOpen, :final cause) => CatalogNeedsPerson(
    system: _cs,
    subject: hostToOpen,
    cause: cause,
  ),
  CatalogTooLarge(:final limitBytes, :final cause) => CatalogTooLarge(
    system: _cs,
    subject: subject,
    limitBytes: limitBytes,
    cause: cause,
  ),
  CatalogBadArchive(:final cause, :final fault) => CatalogBadArchive(
    system: _cs,
    subject: subject,
    cause: cause,
    code: fault.code!,
  ),
  CatalogIncompatible(:final cause, :final fault) => CatalogIncompatible(
    system: _cs,
    subject: subject,
    cause: cause,
    code: fault.code!,
  ),
  CatalogAlreadyAdded(:final cause, :final url, :final name) =>
    CatalogAlreadyAdded(
      system: _cs,
      subject: subject,
      cause: cause,
      url: url,
      name: name,
    ),
  CatalogSystemOff(:final cause) => CatalogSystemOff(
    system: _cs,
    subject: subject,
    cause: cause,
  ),
  CatalogNotListed(:final cause) => CatalogNotListed(
    system: _cs,
    subject: subject,
    cause: cause,
  ),
  CatalogNameClash(:final cause) => CatalogNameClash(
    system: _cs,
    subject: subject,
    cause: cause,
  ),
  CatalogUnexpected(:final cause) => CatalogUnexpected(
    system: _cs,
    subject: subject,
    cause: cause,
  ),
};

/// v2's `_fetchRepository`, without its fetches: what the repository's
/// document [json], fetched at [url], says.
/// - **A bare list** is a plugin list itself: its [parseCloudStreamPlugins]
///   are `plugins`, and it is named after [url]'s host, with no lists.
/// - **A map** needs a non-empty `pluginLists` (its text entries, as v2 read
///   them, each address once: a list named twice gives the same plugins), the
///   lists to fetch; `plugins` is null. Its `name` is the host's when it
///   gives none. A field v2 read as text (`name`, `description`, `iconUrl`)
///   or as a list (`pluginLists`) that is something else is refused, as v2's
///   casts failed on it.
/// - **Anything else** is not a repository.
///
/// It throws [CatalogNotARepository], named by [url]'s host, never its path.
({
  String name,
  String? description,
  String? iconUrl,
  List<String> pluginLists,
  List<Map<String, Object?>>? plugins,
})
parseCloudStreamRepository(Object? json, {required Uri url}) {
  // One that has a repository's fields, and something else in them, is damaged.
  Never refuse(String why, [CatalogFaultCode code = CatalogFaultCode.broken]) =>
      throw CatalogNotARepository(
        system: _cs,
        subject: cloudStreamLabelOf('$url'),
        cause: why,
        code: code,
      );
  if (json is List) {
    return (
      name: url.host,
      description: null,
      iconUrl: null,
      pluginLists: const [],
      plugins: parseCloudStreamPlugins(json),
    );
  }
  if (json is! Map) {
    refuse(
      'it is not a CloudStream repository',
      CatalogFaultCode.notARepository,
    );
  }
  final lists = json['pluginLists'];
  if (lists != null && lists is! List) refuse('its pluginLists is not a list');
  // Each address once (Ruling 2H-55 I1): a list kept twice would add its
  // stored plugins twice at each pass that keeps it.
  final named = <String>{};
  final pluginLists = [
    if (lists is List)
      for (final list in lists)
        if (list is String && named.add(list)) list,
  ];
  if (pluginLists.isEmpty) {
    refuse('the repository lists no plugins', switch (lists) {
      null => CatalogFaultCode.notARepository,
      List(isEmpty: true) => CatalogFaultCode.emptyList,
      // Something is listed, and none of it is an address.
      _ => CatalogFaultCode.broken,
    });
  }
  final name = json['name'];
  if (name != null && name is! String) refuse('its name is not text');
  final description = json['description'];
  if (description != null && description is! String) {
    refuse('its description is not text');
  }
  final iconUrl = json['iconUrl'];
  if (iconUrl != null && iconUrl is! String) refuse('its iconUrl is not text');
  return (
    name: name as String? ?? url.host,
    description: description as String?,
    iconUrl: iconUrl as String?,
    pluginLists: pluginLists,
    plugins: null,
  );
}

/// v2's `_parsePlugins`, read tolerantly: each entry of the plugin list
/// [json] with a text `url` and a text `internalName` (or, with none, a text
/// `name`), as v2's `CsPluginInfo.toJson` would write it, sorted by name
/// ignoring case, entries of one name in their order. Something that is no
/// list gives none.
///
/// An entry whose fields v2's `CsPluginInfo.fromJson` would fail to read, a
/// `version` that is no number say, is dropped alone, where v2 dropped its
/// whole list; one with a field of the wrong type it reads past keeps the
/// field's default.
List<Map<String, Object?>> parseCloudStreamPlugins(Object? json) {
  if (json is! List) return const [];
  return _sortedByName([for (final entry in json) ?_infoOf(entry)]);
}

/// [entry], one plugin of a list, as v2's `CsPluginInfo.toJson` wrote it,
/// or null when it does not read. Never throws.
Map<String, Object?>? _infoOf(Object? entry) {
  try {
    if (entry is! Map) return null;
    final url = entry['url'];
    final internalName = entry['internalName'] ?? entry['name'];
    if (url is! String || internalName is! String) return null;
    final version = entry['version'];
    if (version != null && version is! num) return null;
    final name = entry['name'];
    final status = entry['status'];
    final authors = entry['authors'];
    final description = entry['description'];
    final tvTypes = entry['tvTypes'];
    final language = entry['language'];
    final iconUrl = entry['iconUrl'];
    final fileSize = entry['fileSize'];
    return {
      'internalName': internalName,
      'name': name is String ? name : internalName,
      'url': url,
      'version': version is num ? version.toInt() : 0,
      'status': status is num ? status.toInt() : 1,
      'authors': [
        if (authors is List)
          for (final author in authors)
            if (author is String) author,
      ],
      'description': description is String ? description : null,
      'tvTypes': [
        if (tvTypes is List)
          for (final type in tvTypes)
            if (type is String) type,
      ],
      'language': language is String ? language : null,
      'iconUrl': iconUrl is String ? iconUrl.replaceAll('%size%', '128') : null,
      'fileSize': fileSize is num ? fileSize.toInt() : null,
    };
  } on Object {
    return null;
  }
}

/// [plugins] sorted by name, ignoring case, as v2 sorted them, plugins of one
/// name in their order.
List<T> _sortedByName<T>(List<T> plugins, [String Function(T plugin)? nameOf]) {
  final name = nameOf ?? (T plugin) => (plugin as Map)['name'] as String;
  final keyed = [
    for (final (index, plugin) in plugins.indexed)
      (key: name(plugin).toLowerCase(), index: index, plugin: plugin),
  ];
  keyed.sort((a, b) {
    final byName = a.key.compareTo(b.key);
    return byName != 0 ? byName : a.index.compareTo(b.index);
  });
  return [for (final one in keyed) one.plugin];
}

/// The name a plugin's file takes, v2's: [internalName] with every unit
/// that is not `[A-Za-z0-9._-]` made `_`. So `@` is never in it.
String cloudStreamFileName(String internalName) {
  final out = StringBuffer();
  for (var i = 0; i < internalName.length; i++) {
    final unit = internalName.codeUnitAt(i);
    final kept =
        (unit >= 0x41 && unit <= 0x5A) ||
        (unit >= 0x61 && unit <= 0x7A) ||
        (unit >= 0x30 && unit <= 0x39) ||
        unit == 0x2E ||
        unit == 0x5F ||
        unit == 0x2D;
    out.writeCharCode(kept ? unit : 0x5F);
  }
  return out.toString();
}

/// One plugin a repository's listing offers: the little of it the catalog asks
/// for. An action has every plugin of the system's lists at hand, so none
/// keeps more (plan 6C-1); an install reads the rest of its own
/// ([readCloudStreamInfos]).
@immutable
final class CloudStreamEntry {
  /// What [info] says, v2's `CsPluginInfo.toJson` as
  /// [parseCloudStreamPlugins] reads it, of a plugin of [list].
  CloudStreamEntry(Map<String, Object?> info, {this.list})
    : internalName = info['internalName']! as String,
      name = info['name']! as String,
      version = info['version']! as int,
      url = info['url']! as String;

  /// The plugin list it came from; null when the listing does not say (2C's
  /// import, or a repository that is a plugin list itself).
  final String? list;

  /// Unique within its repository: its id's and its file's name.
  final String internalName;

  final String name;
  final int version;

  /// The `.cs3` download.
  final String url;
}

/// A repository's stored listing, read.
@immutable
final class CloudStreamListing {
  const CloudStreamListing({
    required this.name,
    required this.description,
    required this.iconUrl,
    required this.entries,
    required this.listEtags,
    this.listLengths = const {},
  });

  final String? name;
  final String? description;
  final String? iconUrl;

  /// Its plugins, sorted by name.
  final List<CloudStreamEntry> entries;

  /// Its plugin lists, in order, each with its etag: empty for a repository
  /// that is a plugin list itself, and null for a listing that records none
  /// (2C's import), which is never fetched conditionally.
  final Map<String, String?>? listEtags;

  /// How long the plugins are that the listing names each plugin list for, as
  /// it stores them, added up, in `String.length`: what a build keeps of its
  /// text when that list is kept, and what they count then. Of plugins that
  /// name no list (2C's import) only the build can tell which it keeps.
  final Map<String, int> listLengths;
}

/// [listing], a row's stored listing, read, its plugins decoded one at a time:
/// null when there is none, or one that will not read. Never throws.
CloudStreamListing? readCloudStreamListing(String? listing) {
  if (listing == null) return null;
  try {
    final root = jsonValueIn(listing);
    if (!isJsonObject(listing, root)) return null;
    final members = jsonMembersIn(listing, root);
    String? text(String name) => _textOf(_memberOf(listing, members, name));
    final entries = <CloudStreamEntry>[];
    final lengths = <String, int>{};
    for (final (:info, :list, :span) in _storedPlugins(listing, members)) {
      entries.add(CloudStreamEntry(info, list: list));
      if (list == null) continue;
      lengths[list] = (lengths[list] ?? 0) + span.end - span.start;
    }
    return CloudStreamListing(
      name: text('name'),
      description: text('description'),
      iconUrl: text('iconUrl'),
      entries: entries,
      listEtags: _etagsOf(listing, members),
      listLengths: lengths,
    );
  } on Object {
    return null;
  }
}

/// [value] when it is text; else null.
String? _textOf(Object? value) => value is String ? value : null;

/// The member [name] of the object in [text] whose [members] these are,
/// decoded; null when it has none.
Object? _memberOf(String text, Map<String, JsonSpan> members, String name) =>
    switch (members[name]) {
      final span? => jsonDecodeAt(text, span),
      null => null,
    };

/// One plugin of a stored listing, the list it names, and where it stands in
/// the listing's text.
typedef _StoredPlugin = ({
  Map<String, Object?> info,
  String? list,
  JsonSpan span,
});

/// The plugins that read of the stored listing [text], whose [members] these
/// are, in order, decoded as they are asked for.
Iterable<_StoredPlugin> _storedPlugins(
  String text,
  Map<String, JsonSpan> members,
) sync* {
  final plugins = members['plugins'];
  if (plugins == null) return;
  for (final span in jsonElementsIn(text, plugins)) {
    final raw = jsonDecodeAt(text, span);
    if (raw is! Map) continue;
    final info = _infoOf(raw);
    if (info == null) continue;
    yield (info: info, list: _textOf(raw[_listKey]), span: span);
  }
}

/// What the stored listing [text], whose [members] these are, says of each of
/// its plugins, in order, decoded as it is asked for: v2's
/// `CsPluginInfo.toJson`. A plugin the catalog can't read isn't among them.
Iterable<Map<String, Object?>> cloudStreamInfosIn(
  String text,
  Map<String, JsonSpan> members,
) => _storedPlugins(text, members).map((plugin) => plugin.info);

/// The etag of each plugin list the stored listing [text], whose [members]
/// these are, names; null when it records none.
Map<String, String?>? _etagsOf(String text, Map<String, JsonSpan> members) {
  final etags = _memberOf(text, members, 'listEtags');
  if (etags is! Map) return null;
  return {
    for (final MapEntry(:key, :value) in etags.entries)
      if (key is String) key: _textOf(value),
  };
}

/// One row's stored listing, [listing], read as [readCloudStreamListing] reads
/// it: in one `Isolate.run` when it is 16 KiB or more, in place otherwise. An
/// action reads the listings it needs one after another, so no more than one
/// of them is in memory as text, whatever they come to together (plan 6C-1).
Future<CloudStreamListing?> readCloudStreamRow(String listing) =>
    _readOn(() => readCloudStreamListing(listing), length: listing.length);

/// All that [listing], a repository's, says of each of [entries], plugins read
/// of it, in their order: v2's `CsPluginInfo.toJson`, the `info` of a plugin's
/// details when it is installed; null for one [listing] doesn't have. Of
/// plugins of one name and version it is the first, as the catalog chooses.
///
/// It goes through [listing] once, however many [entries] are, where
/// [readCloudStreamRow] reads.
Future<List<Map<String, Object?>?>> readCloudStreamInfos(
  String listing,
  List<CloudStreamEntry> entries,
) => _readOn(() => _infosIn(listing, entries), length: listing.length);

List<Map<String, Object?>?> _infosIn(
  String listing,
  List<CloudStreamEntry> entries,
) {
  final infos = <(Object?, Object?), Map<String, Object?>?>{
    for (final entry in entries) (entry.internalName, entry.version): null,
  };
  var left = infos.length;
  final members = jsonMembersIn(listing, jsonValueIn(listing));
  for (final (:info, list: _, span: _) in _storedPlugins(listing, members)) {
    final key = (info['internalName'], info['version']);
    if (!infos.containsKey(key) || infos[key] != null) continue;
    infos[key] = info;
    if (--left == 0) break;
  }
  return [
    for (final entry in entries) infos[(entry.internalName, entry.version)],
  ];
}

/// [read], a read that only decodes, of a listing of [length] characters: in
/// place under 16 KiB, on the worker at or over it.
Future<R> _readOn<R>(R Function() read, {required int length}) async {
  ({R read, String? isolate}) noted() =>
      (read: read(), isolate: Isolate.current.debugName);
  final answer = length >= kExtensionHttpHeadBytes
      ? await runExtensionWorker(noted, debugName: _worker)
      : noted();
  debugCloudStreamListingReadOn = answer.isolate;
  return answer.read;
}

/// The details an install of the plugin [info] writes (plan 2H-8): `info`,
/// `repositoryUrl`, `file` (relative to the CloudStream folder, with `/`),
/// and its `providers` and `extractors`, as v2's `CsInstalledPlugin.toJson`
/// kept them. A fresh install knows none. An update keeps [previous]'s,
/// the details of the version it replaces, and leaves out `hasSettings`, for
/// the next load to tell. What the old version said of it stays as
/// `hadSettings` until then, so its gear doesn't blink (plan 6D-R8). In one
/// `Isolate.run`, whatever its size; [previous] that does not read is a fresh
/// install's. Never throws but for a worker
/// that cannot run.
Future<String> cloudStreamDetails({
  required Map<String, Object?> info,
  required String repositoryUrl,
  required String file,
  String? previous,
}) async {
  final built = await runExtensionWorker(
    () => _details(info, repositoryUrl, file, previous),
    debugName: _worker,
  );
  debugCloudStreamListingReadOn = built.isolate;
  return built.details;
}

({String details, String? isolate}) _details(
  Map<String, Object?> info,
  String repositoryUrl,
  String file,
  String? previous,
) {
  String fresh() => jsonEncode({
    'info': info,
    'repositoryUrl': repositoryUrl,
    'file': file,
    'providers': const <Object?>[],
    'extractors': 0,
  });
  final isolate = Isolate.current.debugName;
  if (previous == null) return (details: fresh(), isolate: isolate);
  try {
    final decoded = jsonDecode(previous);
    if (decoded is! Map) return (details: fresh(), isolate: isolate);
    final providers = decoded['providers'];
    final extractors = decoded['extractors'];
    final has = decoded['hasSettings'];
    final had = has is bool ? has : decoded['hadSettings'];
    return (
      details: jsonEncode({
        'info': info,
        'repositoryUrl': repositoryUrl,
        'file': file,
        'providers': providers is List ? providers : const <Object?>[],
        'extractors': extractors is num ? extractors.toInt() : 0,
        if (had is bool) 'hadSettings': had,
      }),
      isolate: isolate,
    );
  } on Object {
    return (details: fresh(), isolate: isolate);
  }
}

/// The id of the plugin [internalName] that the repository stored at
/// [repositoryUrl] lists, made from the repository's [slug]
/// (`ExtensionIds.cloudStreamSlug`): `ExtensionIds.cloudStream`'s.
ExtensionId cloudStreamPluginId(String slug, String internalName) =>
    ExtensionId(_cs, '$slug/$internalName');
