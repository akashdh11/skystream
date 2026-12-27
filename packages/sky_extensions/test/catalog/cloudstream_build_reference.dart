// CloudStream's listing builder as it was before plan 6C-1, kept word for word
// but for its isolate's name: it decodes the stored listing and every body
// into whole trees, and encodes the listing as one. The builder of today must
// write the same text, to the byte, because a check compares listings by it,
// and people's installed plugins are found by what it holds:
// `cloudstream_build_test.dart` compares the two.
//
// What it calls is frozen here too, so that a change of the catalog's own
// reading shows. It differs from today's on purpose in two things: it takes a
// document or a list nested however deep, and writes a listing however long.
import 'dart:convert';
import 'dart:typed_data';

import 'package:sky_extensions/src/catalog/cloudstream_listing.dart'
    show
        CloudStreamListAnswer,
        CloudStreamListFetched,
        parseCloudStreamRepository;

/// One plugin, as the builder before plan 6C-1 held it.
final class ReferenceEntry {
  const ReferenceEntry(this.info, {this.list});

  final Map<String, Object?> info;
  final String? list;

  String get internalName => info['internalName']! as String;

  String get name => info['name']! as String;
}

typedef ReferenceListing = ({
  String listing,
  List<ReferenceEntry> entries,
  List<String?> refusals,
  String? refusal,
});

const String _listKey = 'pluginList';

/// What the builder before plan 6C-1 made of these answers.
ReferenceListing referenceCloudStreamListing({
  required String url,
  required String name,
  required String? description,
  required String? iconUrl,
  required String? stored,
  required List<CloudStreamListAnswer> lists,
}) {
  try {
    final kept = _read(stored);
    final keptEtags = kept?.listEtags ?? const <String, String?>{};
    final entries = <ReferenceEntry>[];
    final etags = <String, String?>{};
    final refusals = <String?>[];
    var anyKept = false;
    for (final answer in lists) {
      String? refusal;
      if (answer is CloudStreamListFetched) {
        final body = answer.body;
        Object? json;
        if (_isWebPage(body)) {
          refusal = 'the address answered with a web page, not a list';
        } else {
          try {
            json = jsonDecode(utf8.decode(body, allowMalformed: true));
            if (json is! List) refusal = 'it is not a list of plugins';
          } on FormatException {
            refusal = 'the answer is not JSON';
          }
        }
        if (refusal == null) {
          for (final info in _parsePlugins(json)) {
            entries.add(ReferenceEntry(info, list: answer.url));
          }
          etags[answer.url] = answer.etag;
          refusals.add(null);
          continue;
        }
      }
      anyKept = true;
      for (final entry in kept?.entries ?? const <ReferenceEntry>[]) {
        if (entry.list == answer.url) entries.add(entry);
      }
      etags[answer.url] = keptEtags[answer.url];
      refusals.add(refusal);
    }
    if (anyKept && kept != null) {
      final offered = {for (final entry in entries) entry.internalName};
      for (final entry in kept.entries) {
        if (entry.list == null && !offered.contains(entry.internalName)) {
          entries.add(entry);
        }
      }
    }
    return _encoded(
      url: url,
      name: name,
      description: description,
      iconUrl: iconUrl,
      entries: _sortedByName(entries, (entry) => entry.name),
      listEtags: etags,
      refusals: refusals,
    );
  } on Object catch (error) {
    return (
      listing: '',
      entries: const <ReferenceEntry>[],
      refusals: const <String?>[],
      refusal: 'it could not be read (${error.runtimeType})',
    );
  }
}

/// The listing the document [body] of the repository stored at [url] gave
/// before plan 6C-1, answered at [at], when it is a bare list.
ReferenceListing referenceCloudStreamBareListing(
  Uint8List body, {
  required String url,
  required Uri at,
}) {
  final json = jsonDecode(utf8.decode(body, allowMalformed: true));
  return _encoded(
    url: url,
    name: parseCloudStreamRepository(json, url: at).name,
    description: null,
    iconUrl: null,
    entries: [for (final info in _parsePlugins(json)) ReferenceEntry(info)],
    listEtags: const {},
    refusals: const [],
  );
}

ReferenceListing _encoded({
  required String url,
  required String name,
  required String? description,
  required String? iconUrl,
  required List<ReferenceEntry> entries,
  required Map<String, String?> listEtags,
  required List<String?> refusals,
}) => (
  listing: jsonEncode({
    'url': url,
    'name': name,
    'description': description,
    'iconUrl': iconUrl,
    'plugins': [
      for (final entry in entries) {...entry.info, _listKey: ?entry.list},
    ],
    'listEtags': listEtags,
  }),
  entries: entries,
  refusals: refusals,
  refusal: null,
);

({List<ReferenceEntry> entries, Map<String, String?>? listEtags})? _read(
  String? listing,
) {
  if (listing == null) return null;
  try {
    final decoded = jsonDecode(listing);
    if (decoded is! Map) return null;
    final plugins = decoded['plugins'];
    final etags = decoded['listEtags'];
    String? text(Object? value) => value is String ? value : null;
    return (
      entries: [
        if (plugins is List)
          for (final raw in plugins)
            if (_infoOf(raw) case final info?)
              ReferenceEntry(
                info,
                list: raw is Map ? text(raw[_listKey]) : null,
              ),
      ],
      listEtags: etags is Map
          ? {
              for (final MapEntry(:key, :value) in etags.entries)
                if (key is String) key: text(value),
            }
          : null,
    );
  } on Object {
    return null;
  }
}

List<Map<String, Object?>> _parsePlugins(Object? json) {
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

/// Whether [body]'s text starts with `<`, after a byte-order mark and white
/// space: a web page, not JSON (v2's `trimLeft().startsWith('<')`).
bool _isWebPage(Uint8List body) {
  var at = 0;
  if (body.length >= 3 &&
      body[0] == 0xEF &&
      body[1] == 0xBB &&
      body[2] == 0xBF) {
    at = 3;
  }
  while (at < body.length &&
      (body[at] == 0x20 || (body[at] >= 0x09 && body[at] <= 0x0D))) {
    at++;
  }
  return at < body.length && body[at] == 0x3C;
}
