part of 'skystream_listing.dart';

/// What one plugin list answered in a check.
sealed class SkyStreamListAnswer {
  const SkyStreamListAnswer(this.url);

  /// The list's address, as its manifest names it.
  final String url;
}

/// A list fetched: its body, and its etag.
final class SkyStreamListFetched extends SkyStreamListAnswer {
  const SkyStreamListFetched(super.url, {required this.body, this.etag});

  final Uint8List body;
  final String? etag;
}

/// A list kept as stored: it answered 304, or its fetch failed.
final class SkyStreamListKept extends SkyStreamListAnswer {
  const SkyStreamListKept(super.url);
}

/// A repository's listing as a check builds it, its lists as they now are,
/// and, per list, why a fetched one could not be read, which then keeps its
/// stored plugins; or, when the check fails, why no listing could be built,
/// as [refusal], or that its build would hold more than
/// [kCatalogListingFetchMaxBytes], as [tooLarge].
///
/// `codes` and `code` say the same as `refusals` and `refusal`, as data. A list
/// has a code without a refusal when it was taken, though none of its entries
/// reads ([kCatalogNoneRead]).
typedef SkyStreamBuiltListing = ({
  String listing,
  List<SkyStreamStoredList> lists,
  List<String?> refusals,
  List<CatalogFaultCode?> codes,
  String? refusal,
  CatalogFaultCode? code,
  bool tooLarge,
});

/// The listing a repository's check stores: its manifest, [manifest], the
/// bytes fetched, decoded as UTF-8 (malformed bytes allowed) and encoded
/// again, or, when null (it answered 304), the one stored; then each of
/// [lists] in order, a fetched one with its plugins as served and its etag, a
/// kept one, or a fetched one that is no list of plugins, with the plugins
/// and the etag stored for it (none when none are). [leadsTo] stands in it as
/// [SkyStreamListing.leadsTo] says.
///
/// **It goes through the app's one gate** ([catalogBuildGate]): one listing
/// is built at a time, whatever the system.
///
/// **It keeps what it needs and no more** (plan 6C-1). [stored] reads the
/// row's stored listing, null when it has none. It is asked inside the gate,
/// and only when something of it is kept: not when the manifest and every
/// list were fetched, unless one of those turns out to be no list, when the
/// listing is built again with that one kept. A body is no tree: its entries
/// are decoded and encoded one at a time. Of the stored text, a kept list's
/// plugins are copied as they stand, which is what encoding them again would
/// write, since every stored listing is `jsonEncode`'s own text.
///
/// What goes into it counts toward [kCatalogListingFetchMaxBytes]: the
/// manifest and each body, in the bytes fetched, and what is kept of the
/// stored text, the manifest and each list's plugins, in `String.length`. Past
/// it, nothing is built; nor once what is written has grown past it, as
/// numbers do (`1e20`). What is in memory can be more: with anything kept, the
/// whole stored text is, up to the limit again, since its parts are found on
/// the worker.
///
/// It decodes, parses and encodes on the worker, whatever the size of what it
/// is handed. The building never throws (Ruling 2H-38): a manifest nested
/// deeper than [kCatalogMaxJsonDepth], and whatever throws in it, by the
/// throw's type, is the answer's refusal; a list nested so deep is refused and
/// kept as one that is no JSON is. Only [stored], or a worker that cannot run
/// or whose answer cannot come back, throws, for the caller to type.
Future<SkyStreamBuiltListing> buildSkyStreamListing({
  required Uint8List? manifest,
  required Future<String?> Function() stored,
  required List<SkyStreamListAnswer> lists,
  String? leadsTo,
}) => catalogBuildGate.run(() async {
  final keeps =
      manifest == null || lists.any((list) => list is SkyStreamListKept);
  final built = await _builtAway(
    manifest,
    keeps ? await stored() : null,
    lists,
    leadsTo,
  );
  if (keeps || built.refusals.every((refusal) => refusal == null)) return built;
  final again = await _builtAway(manifest, await stored(), [
    for (final (index, list) in lists.indexed)
      built.refusals[index] == null ? list : SkyStreamListKept(list.url),
  ], leadsTo);
  return (
    listing: again.listing,
    lists: again.lists,
    refusals: again.refusal == null ? built.refusals : again.refusals,
    codes: again.refusal == null ? built.codes : again.codes,
    refusal: again.refusal,
    code: again.code,
    tooLarge: again.tooLarge,
  );
});

Future<SkyStreamBuiltListing> _builtAway(
  Uint8List? manifest,
  String? stored,
  List<SkyStreamListAnswer> lists,
  String? leadsTo,
) async {
  final (:built, :isolate) = await runExtensionWorker(
    () => (
      built: _build(manifest, stored, lists, leadsTo),
      isolate: Isolate.current.debugName,
    ),
    debugName: _worker,
  );
  debugSkyStreamListingReadOn = isolate;
  return built;
}

/// The worker. It never throws: a throw is the answer's refusal.
SkyStreamBuiltListing _build(
  Uint8List? manifest,
  String? stored,
  List<SkyStreamListAnswer> answers,
  String? leadsTo,
) {
  try {
    return _buildOrThrow(manifest, stored, answers, leadsTo);
  } on CatalogPastLimit {
    return _nothingBuilt(tooLarge: true);
  } on Object catch (error) {
    return _nothingBuilt(
      refusal: catalogUnreadable(error),
      code: catalogCodeOfUnreadable(error),
    );
  }
}

SkyStreamBuiltListing _nothingBuilt({
  String? refusal,
  CatalogFaultCode? code,
  bool tooLarge = false,
}) => (
  listing: '',
  lists: const [],
  refusals: const [],
  codes: const [],
  refusal: refusal,
  code: code,
  tooLarge: tooLarge,
);

SkyStreamBuiltListing _buildOrThrow(
  Uint8List? fetchedManifest,
  String? stored,
  List<SkyStreamListAnswer> answers,
  String? leadsTo,
) {
  final kept = _KeptText.of(stored);
  var held = fetchedManifest?.length ?? kept.manifestLength;
  for (final answer in answers) {
    held += switch (answer) {
      SkyStreamListFetched(:final body) => body.length,
      SkyStreamListKept(:final url) => kept.pluginsLengthOf(url),
    };
  }
  if (held > kCatalogListingFetchMaxBytes) return _nothingBuilt(tooLarge: true);
  final manifest = fetchedManifest != null
      ? _decoded(fetchedManifest)
      : kept.manifest;
  final out = StringBuffer('{"manifest":')
    ..write(jsonEncode(manifest))
    ..write(leadsTo == null ? '' : ',"$_leadsTo":${jsonEncode(leadsTo)}')
    ..write(',"lists":[');
  final lists = <SkyStreamStoredList>[];
  final refusals = <String?>[];
  final codes = <CatalogFaultCode?>[];
  for (final (index, answer) in answers.indexed) {
    if (index > 0) out.write(',');
    final CatalogListRead read = answer is SkyStreamListFetched
        ? _writeFetched(out, answer, lists)
        : (refusal: null, code: null);
    refusals.add(read.refusal);
    codes.add(read.code);
    if (answer is SkyStreamListFetched) {
      if (read.refusal == null) continue;
      // Its body is let go for what is stored.
      held += kept.pluginsLengthOf(answer.url) - answer.body.length;
      if (held > kCatalogListingFetchMaxBytes) {
        return _nothingBuilt(tooLarge: true);
      }
    }
    kept.write(out, answer.url, lists);
    ensureWithinListingLimit(out.length);
  }
  out.write(']}');
  return (
    listing: out.toString(),
    lists: lists,
    refusals: refusals,
    codes: codes,
    refusal: null,
    code: null,
    tooLarge: false,
  );
}

/// Writes the list [answer] fetched into [out], as the listing stores it, and
/// adds what it says to [lists]; or writes nothing. Answers why it is no list
/// of plugins, or that none of its entries reads as one.
///
/// Its body is read to its end before anything is written, so one that is no
/// JSON is known for that whatever stands before the mistake; then its
/// entries are decoded and encoded one at a time.
CatalogListRead _writeFetched(
  StringBuffer out,
  SkyStreamListFetched answer,
  List<SkyStreamStoredList> lists,
) {
  final body = utf8.decode(answer.body, allowMalformed: true);
  final JsonSpan plugins;
  try {
    plugins = jsonValueIn(body, maxDepth: kCatalogMaxJsonDepth);
  } on FormatException {
    return (
      refusal: 'the answer is not JSON',
      code: catalogCodeOfShape(answerShapeOf(answer.body)),
    );
  } on JsonTooDeep catch (error) {
    return (refusal: catalogUnreadable(error), code: CatalogFaultCode.broken);
  }
  if (!isJsonList(body, plugins)) {
    return (
      refusal: 'it is not a list of plugins',
      code: CatalogFaultCode.notARepository,
    );
  }
  _writeListHead(out, answer.url, answer.etag);
  final from = out.length;
  final entries = <SkyStreamEntry>[];
  out.write('[');
  var first = true;
  for (final span in jsonElementsIn(body, plugins)) {
    final raw = jsonDecodeAt(body, span);
    if (!first) out.write(',');
    first = false;
    out.write(jsonEncode(raw));
    ensureWithinListingLimit(out.length);
    if (_entryOf(raw) case final entry?) entries.add(entry);
  }
  out.write(']');
  lists.add(
    SkyStreamStoredList(
      url: answer.url,
      etag: answer.etag,
      entries: entries,
      length: out.length - from,
    ),
  );
  out.write('}');
  return (
    refusal: null,
    code: !first && entries.isEmpty ? CatalogFaultCode.broken : null,
  );
}

/// A list's text up to its plugins, which follow, and a `}`.
void _writeListHead(StringBuffer out, String url, String? etag) => out
  ..write('{"url":')
  ..write(jsonEncode(url))
  ..write(',"etag":')
  ..write(jsonEncode(etag))
  ..write(',"plugins":');

/// What a build keeps of a stored listing, by where it stands in its text: the
/// manifest, and each plugin list by its address, the last of those stored
/// under one. A listing that is none, or no JSON object, keeps nothing.
final class _KeptText {
  const _KeptText._(this._text, this._manifest, this._lists);

  factory _KeptText.of(String? stored) {
    const nothing = _KeptText._('', null, {});
    if (stored == null) return nothing;
    final JsonSpan root;
    try {
      root = jsonValueIn(stored);
    } on FormatException {
      return nothing;
    }
    final members = jsonMembersIn(stored, root);
    final lists = <String, _StoredListText>{};
    if (members['lists'] case final all?) {
      for (final span in jsonElementsIn(stored, all)) {
        final list = _StoredListText.at(stored, span);
        if (list != null) lists[list.url] = list;
      }
    }
    return _KeptText._(stored, members['manifest'], lists);
  }

  final String _text;
  final JsonSpan? _manifest;
  final Map<String, _StoredListText> _lists;

  /// The stored manifest, decoded; null when there is none.
  Object? get manifest => switch (_manifest) {
    final span? => jsonDecodeAt(_text, span),
    null => null,
  };

  int get manifestLength => _lengthOf(_manifest);

  int pluginsLengthOf(String url) => _lengthOf(_lists[url]?.plugins);

  /// Writes the list at [url] into [out] as it is stored, its plugins copied
  /// as they stand, and adds what it says to [lists]; one with no plugins and
  /// no etag when none is stored.
  void write(StringBuffer out, String url, List<SkyStreamStoredList> lists) {
    final list = _lists[url];
    final plugins = list?.plugins;
    _writeListHead(out, url, list?.etag);
    out
      ..write(
        plugins == null ? '[]' : _text.substring(plugins.start, plugins.end),
      )
      ..write('}');
    lists.add(
      list?.read(_text) ??
          SkyStreamStoredList(
            url: url,
            etag: null,
            entries: const [],
            length: 0,
          ),
    );
  }
}

/// A collection's listing, as a check stores it: `{"manifest": {…}}`, its
/// manifest, [manifest], the bytes fetched, decoded as UTF-8 (malformed
/// bytes allowed) and encoded again, and beside it [leadsTo], as
/// [SkyStreamListing.leadsTo] says; or, as [refusal], why it could not be
/// built. It goes through the app's one gate ([catalogBuildGate]).
///
/// It decodes and encodes in one `Isolate.run`, whatever [manifest]'s size.
/// The building never throws: a manifest nested deeper than
/// [kCatalogMaxJsonDepth], and whatever throws in it, is the refusal. Only a
/// worker that cannot run, or whose answer cannot come back, throws, for the
/// caller to type.
Future<({String listing, String? refusal, CatalogFaultCode? code})>
buildSkyStreamCollectionListing(Uint8List manifest, {String? leadsTo}) =>
    catalogBuildGate.run(() async {
      final built = await runExtensionWorker(
        () => _collection(manifest, leadsTo),
        debugName: _worker,
      );
      debugSkyStreamListingReadOn = built.isolate;
      return (listing: built.listing, refusal: built.refusal, code: built.code);
    });

/// The worker. It never throws: a throw is the answer's refusal.
({String listing, String? refusal, CatalogFaultCode? code, String? isolate})
_collection(Uint8List manifest, String? leadsTo) {
  final isolate = Isolate.current.debugName;
  try {
    return (
      listing: jsonEncode({'manifest': _decoded(manifest), _leadsTo: ?leadsTo}),
      refusal: null,
      code: null,
      isolate: isolate,
    );
  } on Object catch (error) {
    return (
      listing: '',
      refusal: catalogUnreadable(error),
      code: catalogCodeOfUnreadable(error),
      isolate: isolate,
    );
  }
}

/// [body], a fetched manifest, decoded as UTF-8 (malformed bytes allowed), as
/// the manifest's read decoded it. Throws [JsonTooDeep] for one that may not be
/// encoded again.
Object? _decoded(Uint8List body) {
  final text = utf8.decode(body, allowMalformed: true);
  jsonValueIn(text, maxDepth: kCatalogMaxJsonDepth);
  return jsonDecode(text);
}
