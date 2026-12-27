part of 'cloudstream_listing.dart';

/// What a repository's document says: the plugin lists a map names, with
/// its name, description and icon; or, for a bare list, its listing, built;
/// or, as [refusal], why it is no repository, and as `code` the same as data.
typedef CloudStreamDocument = ({
  String name,
  String? description,
  String? iconUrl,
  List<String> pluginLists,
  CloudStreamBuiltListing? built,
  String? refusal,
  CatalogFaultCode? code,
});

/// [body], the document the repository stored at [url] answered at [at],
/// read: a web page (its text starts with `<`, a login or a bot check) is
/// refused before it is decoded, as v2 said so; then it is decoded as UTF-8
/// (malformed bytes allowed) and parsed ([parseCloudStreamRepository]). One
/// nested deeper than [kCatalogMaxJsonDepth] is refused.
///
/// A bare list's listing is built at once, as [buildCloudStreamListing] builds
/// one, so a body that opens a list goes through the app's one gate
/// ([catalogBuildGate]); any other is a read, and doesn't.
///
/// All of it runs in one `Isolate.run`, whatever [body]'s size. The reading
/// never throws: what throws in it is a refusal naming the throw's type. Only
/// a worker that cannot run throws, for the caller to type.
Future<CloudStreamDocument> readCloudStreamDocument(
  Uint8List body, {
  required String url,
  required Uri at,
}) async {
  final read = _opening(body) == _openList
      ? await catalogBuildGate.run(() => _documentAway(body, url, at))
      : await _documentAway(body, url, at);
  debugCloudStreamListingReadOn = read.isolate;
  return read.document;
}

typedef _ReadDocument = ({CloudStreamDocument document, String? isolate});

Future<_ReadDocument> _documentAway(Uint8List body, String url, Uri at) =>
    runExtensionWorker(
      () => (
        document: _document(body, url, at),
        isolate: Isolate.current.debugName,
      ),
      debugName: _worker,
    );

/// The worker. It never throws: a throw is the answer's refusal.
CloudStreamDocument _document(Uint8List body, String url, Uri at) {
  CloudStreamDocument refused(String why, CatalogFaultCode? code) => (
    name: '',
    description: null,
    iconUrl: null,
    pluginLists: const [],
    built: null,
    refusal: why,
    code: code,
  );
  if (_opening(body) == _openTag) {
    return refused(
      'the address answered with a web page, not a repository',
      catalogCodeOfShape(answerShapeOf(body)),
    );
  }
  try {
    final text = utf8.decode(body, allowMalformed: true);
    final root = jsonValueIn(text, maxDepth: kCatalogMaxJsonDepth);
    final isList = isJsonList(text, root);
    final parsed = parseCloudStreamRepository(
      isList ? const <Object?>[] : _documentMap(text, root),
      url: at,
    );
    return (
      name: parsed.name,
      description: parsed.description,
      iconUrl: parsed.iconUrl,
      pluginLists: parsed.pluginLists,
      built: isList ? _builtBare(text, root, url, parsed.name) : null,
      refusal: null,
      code: null,
    );
  } on FormatException {
    return refused(
      'the answer is not JSON',
      catalogCodeOfShape(answerShapeOf(body)),
    );
  } on CatalogNotARepository catch (error) {
    return refused(
      '${error.cause ?? 'it is not a repository'}',
      error.fault.code,
    );
  } on Object catch (error) {
    return refused(catalogUnreadable(error), catalogCodeOfUnreadable(error));
  }
}

/// What [parseCloudStreamRepository] reads of the document at [root] of
/// [text], decoded, and nothing else of it; null when it is no object.
Map<String, Object?>? _documentMap(String text, JsonSpan root) {
  if (!isJsonObject(text, root)) return null;
  final members = jsonMembersIn(text, root);
  return {
    for (final name in const ['name', 'description', 'iconUrl', 'pluginLists'])
      name: _memberOf(text, members, name),
  };
}

/// The listing of the repository stored at [url], a bare list itself, which
/// is at [list] of [text]: named [name], and naming no list.
CloudStreamBuiltListing _builtBare(
  String text,
  JsonSpan list,
  String url,
  String name,
) {
  final plugins = <_Plugin>[];
  try {
    final noneRead = _readServed(text, list, plugins, _Room());
    return _encoded(
      url: url,
      name: name,
      description: null,
      iconUrl: null,
      plugins: plugins,
      listEtags: const {},
      refusals: const [],
      codes: [if (noneRead) CatalogFaultCode.broken],
    );
  } on CatalogPastLimit {
    return _nothingBuilt(tooLarge: true);
  }
}

/// `<`, which opens a web page.
const int _openTag = 0x3C;

/// `[`, which opens a list.
const int _openList = 0x5B;

/// The byte [body]'s text opens with, after a byte-order mark and white space
/// (v2's `trimLeft()`); -1 when there is none.
int _opening(Uint8List body) {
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
  return at < body.length ? body[at] : -1;
}

/// What one plugin list answered in a check.
sealed class CloudStreamListAnswer {
  const CloudStreamListAnswer(this.url);

  /// The list's address, as the document names it.
  final String url;
}

/// A list fetched: its body, and its etag.
final class CloudStreamListFetched extends CloudStreamListAnswer {
  const CloudStreamListFetched(super.url, {required this.body, this.etag});

  final Uint8List body;
  final String? etag;
}

/// A list kept as stored: it answered 304, or its fetch failed.
final class CloudStreamListKept extends CloudStreamListAnswer {
  const CloudStreamListKept(super.url);
}

/// A repository's listing as a check builds it: the text to store, its
/// plugins, and, per list, why a fetched one could not be read, which then
/// keeps its stored plugins; or why none could be built, as [refusal], or that
/// more than [kCatalogListingFetchMaxBytes] would go into it or come out of
/// it, as [tooLarge].
///
/// `codes` and `code` say the same as `refusals` and `refusal`, as data. A list
/// has a code without a refusal when it was taken, though none of its entries
/// reads ([kCatalogNoneRead]); so has a bare list, as the only one.
typedef CloudStreamBuiltListing = ({
  String listing,
  List<CloudStreamEntry> entries,
  List<String?> refusals,
  List<CatalogFaultCode?> codes,
  String? refusal,
  CatalogFaultCode? code,
  bool tooLarge,
});

/// The listing a check of the repository stored at [url] stores, named
/// [name] with [description] and [iconUrl], from its [lists] in order:
/// - **a list fetched** gives its plugins, each naming it, and its etag;
///   unless it is a web page, no JSON, nested deeper than
///   [kCatalogMaxJsonDepth], or no list, when it is refused and kept;
/// - **a list kept**, or refused, gives the plugins the stored listing names
///   it for, and the etag it keeps for it, none when it keeps none. Where the
///   stored listing names no list for its plugins (2C's import), the plugins
///   it holds that no list read now offers are kept, unnamed.
///
/// Its plugins are sorted by name, the kept ones written again in v2's full
/// shape as the fetched ones are: an import's are stored as v2 left them.
///
/// **It goes through the app's one gate** ([catalogBuildGate]): one listing
/// is built at a time, whatever the system.
///
/// **It keeps what it needs and no more** (plan 6C-1). [stored] reads the
/// row's stored listing, null when it has none. It is asked inside the gate,
/// and only when something of it is kept: not when every list was fetched,
/// unless one of those is refused, when the listing is built again with that
/// one kept. Fetched and stored plugins are decoded and encoded one at a
/// time.
///
/// What goes into it counts toward [kCatalogListingFetchMaxBytes]: [counted],
/// what its caller counts for the document, then each list read, by the bytes
/// fetched, and each plugin kept, by how long it is in the stored text. Past
/// it, nothing is built; nor once what is written has grown past it, as v2's
/// full shape makes short entries grow. What is in memory can be more: with
/// anything kept, the whole stored text is, since its parts are found on the
/// worker.
///
/// It decodes, parses and encodes on the worker, whatever the size of what it
/// is handed. The building never throws: what throws in it is the answer's
/// refusal, naming the throw's type. Only [stored], or a worker that cannot
/// run or whose answer cannot come back, throws, for the caller to type.
Future<CloudStreamBuiltListing> buildCloudStreamListing({
  required String url,
  required String name,
  required String? description,
  required String? iconUrl,
  required Future<String?> Function() stored,
  required List<CloudStreamListAnswer> lists,
  int counted = 0,
}) => catalogBuildGate.run(() async {
  Future<CloudStreamBuiltListing> build(
    String? stored,
    List<CloudStreamListAnswer> lists,
  ) => _builtAway((
    url: url,
    name: name,
    description: description,
    iconUrl: iconUrl,
    stored: stored,
    lists: lists,
    counted: counted,
  ));
  final keeps = lists.any((list) => list is CloudStreamListKept);
  final built = await build(keeps ? await stored() : null, lists);
  if (keeps || built.refusals.every((refusal) => refusal == null)) return built;
  final text = await stored();
  // With nothing stored, a refused list gives nothing, as it just did.
  if (text == null) return built;
  final again = await build(text, [
    for (final (index, list) in lists.indexed)
      built.refusals[index] == null ? list : CloudStreamListKept(list.url),
  ]);
  return (
    listing: again.listing,
    entries: again.entries,
    refusals: again.refusal == null ? built.refusals : again.refusals,
    codes: again.refusal == null ? built.codes : again.codes,
    refusal: again.refusal,
    code: again.code,
    tooLarge: again.tooLarge,
  );
});

/// What a build is handed ([buildCloudStreamListing]).
typedef _Job = ({
  String url,
  String name,
  String? description,
  String? iconUrl,
  String? stored,
  List<CloudStreamListAnswer> lists,
  int counted,
});

Future<CloudStreamBuiltListing> _builtAway(_Job job) async {
  final (:built, :isolate) = await runExtensionWorker(
    () => (built: _build(job), isolate: Isolate.current.debugName),
    debugName: _worker,
  );
  debugCloudStreamListingReadOn = isolate;
  return built;
}

/// The worker. It never throws: a throw is the answer's refusal.
CloudStreamBuiltListing _build(_Job job) {
  try {
    return _buildOrThrow(job);
  } on CatalogPastLimit {
    return _nothingBuilt(tooLarge: true);
  } on Object catch (error) {
    return _nothingBuilt(
      refusal: catalogUnreadable(error),
      code: catalogCodeOfUnreadable(error),
    );
  }
}

CloudStreamBuiltListing _nothingBuilt({
  String? refusal,
  CatalogFaultCode? code,
  bool tooLarge = false,
}) => (
  listing: '',
  entries: const [],
  refusals: const [],
  codes: const [],
  refusal: refusal,
  code: code,
  tooLarge: tooLarge,
);

/// A plugin a build has read, and its text as the listing will hold it. Only
/// the entry leaves the worker.
typedef _Plugin = ({CloudStreamEntry entry, String text});

/// [info], a plugin of [list], encoded in v2's full shape, its list named.
_Plugin _plugin(Map<String, Object?> info, String? list) => (
  entry: CloudStreamEntry(info, list: list),
  text: jsonEncode({...info, _listKey: ?list}),
);

CloudStreamBuiltListing _buildOrThrow(_Job job) {
  final room = _Room()..take(job.counted);
  final refusals = <String?>[];
  final codes = <CatalogFaultCode?>[];
  // The plugins of each list, as fetched; null for one that is kept.
  final fetched = <List<_Plugin>?>[];
  for (final answer in job.lists) {
    final plugins = <_Plugin>[];
    final CatalogListRead read = answer is CloudStreamListFetched
        ? _readFetched(answer, plugins, room)
        : (refusal: null, code: null);
    refusals.add(read.refusal);
    codes.add(read.code);
    fetched.add(
      answer is CloudStreamListFetched && read.refusal == null ? plugins : null,
    );
  }
  final kept = {
    for (final (index, answer) in job.lists.indexed)
      if (fetched[index] == null) answer.url: <_Plugin>[],
  };
  final unnamed = <({_Plugin plugin, int length})>[];
  final keptEtags = kept.isEmpty
      ? null
      : _readKept(job.stored, kept, unnamed, room);
  final plugins = [
    for (final (index, answer) in job.lists.indexed)
      ...fetched[index] ?? kept[answer.url]!,
  ];
  if (unnamed.isNotEmpty) {
    // Plugins a listing kept without their list's name: those no list read
    // now offers, which a list that failed may have given.
    final offered = {
      for (final (:entry, text: _) in plugins) entry.internalName,
    };
    for (final (:plugin, :length) in unnamed) {
      if (offered.contains(plugin.entry.internalName)) continue;
      room.keep(length, plugin);
      plugins.add(plugin);
    }
  }
  return _encoded(
    url: job.url,
    name: job.name,
    description: job.description,
    iconUrl: job.iconUrl,
    plugins: plugins,
    listEtags: {
      for (final (index, answer) in job.lists.indexed)
        answer.url: switch (answer) {
          CloudStreamListFetched(:final etag) when fetched[index] != null =>
            etag,
          _ => keptEtags?[answer.url],
        },
    },
    refusals: refusals,
    codes: codes,
  );
}

/// Adds the plugins of the list [answer] fetched to [into]; or adds nothing.
/// Answers why it is no list of plugins, or that none of its entries reads as
/// one.
///
/// Its body is read to its end before any plugin is, so one that is no JSON is
/// known for that whatever stands before the mistake.
CatalogListRead _readFetched(
  CloudStreamListFetched answer,
  List<_Plugin> into,
  _Room room,
) {
  if (_opening(answer.body) == _openTag) {
    return (
      refusal: 'the address answered with a web page, not a list',
      code: catalogCodeOfShape(answerShapeOf(answer.body)),
    );
  }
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
  room.take(answer.body.length);
  final noneRead = _readServed(body, plugins, into, room, list: answer.url);
  return (refusal: null, code: noneRead ? CatalogFaultCode.broken : null);
}

/// Adds the plugins that read of the plugin list at [plugins] of [text], as it
/// was served, to [into], decoded one at a time, each naming [list]. Answers
/// whether it has entries and none of them reads.
bool _readServed(
  String text,
  JsonSpan plugins,
  List<_Plugin> into,
  _Room room, {
  String? list,
}) {
  var entries = 0;
  var read = 0;
  for (final span in jsonElementsIn(text, plugins)) {
    entries++;
    final info = _infoOf(jsonDecodeAt(text, span));
    if (info == null) continue;
    read++;
    final plugin = _plugin(info, list);
    room.write(plugin);
    into.add(plugin);
  }
  return entries > 0 && read == 0;
}

/// Goes through [stored], a row's stored listing, once: adds each plugin it
/// names a list of [kept] for to that list's, and those it names no list for
/// to [unnamed]. Answers the etags it keeps. One that is none, or will not
/// read, keeps nothing.
Map<String, String?>? _readKept(
  String? stored,
  Map<String, List<_Plugin>> kept,
  List<({_Plugin plugin, int length})> unnamed,
  _Room room,
) {
  if (stored == null) return null;
  final JsonSpan root;
  try {
    root = jsonValueIn(stored);
  } on FormatException {
    return null;
  }
  if (!isJsonObject(stored, root)) return null;
  final members = jsonMembersIn(stored, root);
  for (final (:info, :list, :span) in _storedPlugins(stored, members)) {
    final into = kept[list];
    if (list != null && into == null) continue;
    // Written afresh: an import's plugins are stored as v2 left them.
    final plugin = _plugin(info, list);
    final length = span.end - span.start;
    if (into == null) {
      unnamed.add((plugin: plugin, length: length));
    } else {
      room.keep(length, plugin);
      into.add(plugin);
    }
  }
  return _etagsOf(stored, members);
}

/// How much a build has taken in, and how much its plugins come to as it will
/// write them: it stops, with a [CatalogPastLimit], once either is more than
/// [kCatalogListingFetchMaxBytes]. So a list of the shortest entries, which
/// v2's full shape makes many times longer, is given up before all of them
/// are in memory.
final class _Room {
  int _taken = 0;
  int _written = 0;

  /// [length] more of what was fetched goes into the build.
  void take(int length) => ensureWithinListingLimit(_taken += length);

  /// [plugin] will be written.
  void write(_Plugin plugin) =>
      ensureWithinListingLimit(_written += plugin.text.length);

  /// [plugin], [length] long in the stored text, is kept.
  void keep(int length, _Plugin plugin) {
    take(length);
    write(plugin);
  }
}

/// The listing of [plugins], sorted by name, plugins of one name in their
/// order: v2's `CsRepository.toJson` shape and [listEtags]. It is what
/// `jsonEncode` writes of all of it as one map.
CloudStreamBuiltListing _encoded({
  required String url,
  required String name,
  required String? description,
  required String? iconUrl,
  required List<_Plugin> plugins,
  required Map<String, String?> listEtags,
  required List<String?> refusals,
  required List<CatalogFaultCode?> codes,
}) {
  final sorted = _sortedByName(plugins, (plugin) => plugin.entry.name);
  final out = StringBuffer('{"url":')
    ..write(jsonEncode(url))
    ..write(',"name":')
    ..write(jsonEncode(name))
    ..write(',"description":')
    ..write(jsonEncode(description))
    ..write(',"iconUrl":')
    ..write(jsonEncode(iconUrl))
    ..write(',"plugins":[');
  for (final (index, plugin) in sorted.indexed) {
    if (index > 0) out.write(',');
    out.write(plugin.text);
    ensureWithinListingLimit(out.length);
  }
  out
    ..write('],"listEtags":')
    ..write(jsonEncode(listEtags))
    ..write('}');
  return (
    listing: out.toString(),
    entries: [for (final plugin in sorted) plugin.entry],
    refusals: refusals,
    codes: codes,
    refusal: null,
    code: null,
    tooLarge: false,
  );
}
