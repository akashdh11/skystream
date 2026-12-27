// SkyStream's listing builder as it was before plan 6C-1, kept word for word
// but for what it answers besides the text: it decodes the stored listing and
// every body into whole trees, and encodes them as one. The builder of today
// must write the same text, to the byte, because a check compares listings by
// it: `skystream_build_test.dart` compares the two.
import 'dart:convert';
import 'dart:typed_data';

import 'package:sky_extensions/src/catalog/skystream_listing.dart';

typedef ReferenceListing = ({
  String listing,
  List<List<SkyStreamEntry>> entries,
  List<String?> refusals,
  String? refusal,
});

/// What the builder before plan 6C-1 made of these answers.
ReferenceListing referenceSkyStreamListing(
  Uint8List? manifest,
  String? stored,
  List<SkyStreamListAnswer> answers,
) {
  try {
    return _buildOrThrow(manifest, stored, answers);
  } on Object catch (error) {
    return (
      listing: '',
      entries: const [],
      refusals: const [],
      refusal: 'it could not be read (${error.runtimeType})',
    );
  }
}

ReferenceListing _buildOrThrow(
  Uint8List? fetchedManifest,
  String? stored,
  List<SkyStreamListAnswer> answers,
) {
  Map<String, Object?>? storedMap;
  if (stored != null) {
    try {
      final decoded = jsonDecode(stored);
      if (decoded is Map<String, Object?>) storedMap = decoded;
    } on FormatException {
      storedMap = null;
    }
  }
  final manifest = fetchedManifest != null
      ? _decoded(fetchedManifest)
      : storedMap?['manifest'];
  final storedLists = <String, Map<Object?, Object?>>{};
  final rawLists = storedMap?['lists'];
  if (rawLists is List) {
    for (final raw in rawLists) {
      if (raw is Map && raw['url'] is String) {
        storedLists[raw['url'] as String] = raw;
      }
    }
  }
  final out = <Map<String, Object?>>[];
  final entries = <List<SkyStreamEntry>>[];
  final refusals = <String?>[];
  for (final answer in answers) {
    Object? plugins;
    String? etag;
    String? refusal;
    if (answer is SkyStreamListFetched) {
      try {
        final decoded = jsonDecode(
          utf8.decode(answer.body, allowMalformed: true),
        );
        if (decoded is List) {
          plugins = decoded;
          etag = answer.etag;
        } else {
          refusal = 'it is not a list of plugins';
        }
      } on FormatException {
        refusal = 'the answer is not JSON';
      }
    }
    if (plugins == null) {
      final kept = storedLists[answer.url];
      final keptPlugins = kept?['plugins'];
      final keptEtag = kept?['etag'];
      plugins = keptPlugins is List ? keptPlugins : const <Object?>[];
      etag = keptEtag is String ? keptEtag : null;
    }
    out.add({'url': answer.url, 'etag': etag, 'plugins': plugins});
    entries.add(readSkyStreamEntries(plugins));
    refusals.add(refusal);
  }
  return (
    listing: jsonEncode({'manifest': manifest, 'lists': out}),
    entries: entries,
    refusals: refusals,
    refusal: null,
  );
}

Object? _decoded(Uint8List body) =>
    jsonDecode(utf8.decode(body, allowMalformed: true));
