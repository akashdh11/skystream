/// Which system a file belongs to that a person pasted into another system's
/// page (plan 6C-R4). Many hold an address without knowing which of the four it
/// is for, so an add that its own reader refuses looks once more, and names the
/// system it should have been added to.
///
/// **A system is named only when its own add would read the very address that
/// was pasted**, so that nobody is sent on to a page that refuses it too.
///
/// - **A person's add alone asks.** A check of a repository that is there says
///   what it always said.
/// - **It must be sure.** A file is a system's when that system's own reader
///   takes it, with the lists it names where the page has read them, and it
///   bears a mark no other system's has. One that two may claim, or that the
///   page's own system may, is nobody's here: the add keeps the reason it had.
///   The lists of a document that the page cannot read are never fetched: there
///   the document alone decides.
/// - **It never throws,** and it reads on a worker, whatever the file's size.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import '../model/extension_failure.dart';
import '../nuvio/nuvio_models.dart' show NuvioManifest;
import '../runtime/extension_worker.dart';
import '../scheduler/call_scope.dart';
import '../stremio/stremio_address.dart';
import '../stremio/stremio_manifest.dart'
    show StremioManifest, kStremioManifestMaxBytes;
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart'
    show kCatalogMaxListsPerRepository, kCatalogMaxRepositoriesPerCollection;
import 'catalog_json_text.dart';
import 'cloudstream_listing.dart';
import 'skystream_listing.dart';

/// The name of the isolate the last file was looked at on, for tests: `which
/// system`, always a worker. Null when none was since a test set it so.
@visibleForTesting
String? debugWhichSystemReadOn;

/// What a person's add has fetched, for the look: the file at its address, and
/// the lists that file names, as far as the page's own system read it.
final class AddedFiles {
  Uint8List? document;
  final List<Uint8List> lists = [];
}

/// Which of the other systems [file] belongs to, an answer that the reader of
/// [except], the page's own system, could make nothing of; null when it is
/// nobody's, or nobody can be sure. One that is no JSON, or nested deeper than
/// [kCatalogMaxJsonDepth], is nobody's. With [lists], those the file names, it
/// goes by them and by the file.
///
/// It runs on a worker, and never throws: with no worker to run on it is
/// nobody's either.
Future<ExtensionSystem?> whichSystem(
  Uint8List file, {
  List<Uint8List> lists = const [],
  required ExtensionSystem except,
}) async {
  try {
    final (:system, :isolate) = await _lookAway(file, lists, except);
    debugWhichSystemReadOn = isolate;
    return system;
  } on Object {
    return null;
  }
}

typedef _Look = ({ExtensionSystem? system, String? isolate});

/// The closure captures only the three values, so it can be sent.
Future<_Look> _lookAway(
  Uint8List file,
  List<Uint8List> lists,
  ExtensionSystem except,
) => runExtensionWorker(
  () => (
    system: _systemOfFile(file, lists, except),
    isolate: Isolate.current.debugName,
  ),
  debugName: 'which system',
);

/// The worker. A throw is nobody's file.
ExtensionSystem? _systemOfFile(
  Uint8List file,
  List<Uint8List> lists,
  ExtensionSystem except,
) {
  try {
    final text = utf8.decode(file, allowMalformed: true);
    final root = jsonValueIn(text, maxDepth: kCatalogMaxJsonDepth);
    if (isJsonList(text, root)) {
      return _systemOfBareList(_entriesAt(text, root), except);
    }
    final members = jsonMembersIn(text, root);
    final document = {
      for (final name in _marks)
        if (members[name] case final span?) name: jsonDecodeAt(text, span),
    };
    if (lists.isNotEmpty) {
      return _systemOfListed(document, lists.expand(_entriesIn), except);
    }
    final its = _systemOfDocument(document, except);
    // Stremio's own add reads no more than this.
    return its == ExtensionSystem.stremio &&
            file.length > kStremioManifestMaxBytes
        ? null
        : its;
  } on Object {
    return null;
  }
}

/// The entries of the list at [root] of [text], one at a time: a list of some
/// megabytes is large as one tree.
Iterable<Object?> _entriesAt(String text, JsonSpan root) =>
    jsonElementsIn(text, root).map((span) => jsonDecodeAt(text, span));

/// The entries of the plugin list [list]; none when it is no list, which every
/// system's reader passes over.
Iterable<Object?> _entriesIn(Uint8List list) {
  try {
    final text = utf8.decode(list, allowMalformed: true);
    final root = jsonValueIn(text, maxDepth: kCatalogMaxJsonDepth);
    return isJsonList(text, root) ? _entriesAt(text, root) : const [];
  } on Object {
    return const [];
  }
}

/// [whichSystem] of a file that is decoded already, [json], for a reader that
/// has it on a worker of its own: Stremio's. It never throws.
ExtensionSystem? systemOfJson(Object? json, {required ExtensionSystem except}) {
  try {
    return switch (json) {
      List() => _systemOfBareList(json, except),
      Map<String, Object?>() => _systemOfDocument(json, except),
      _ => null,
    };
  } on Object {
    return null;
  }
}

/// The members of a document that tell whose it is.
const _marks = [
  ...['name', 'id', 'packageName', 'description', 'iconUrl'],
  ...['manifestVersion', 'pluginLists', 'repos'],
  ...['version', 'scrapers', 'resources', 'types'],
];

/// The one system whose repository, or add-on, [document] is.
ExtensionSystem? _systemOfDocument(
  Map<String, Object?> document,
  ExtensionSystem except,
) {
  // CloudStream takes any document that names lists, SkyStream's too: what one
  // pasted there holds, its lists say.
  if (except == ExtensionSystem.cloudstream && _cloudStreamTakes(document)) {
    return null;
  }
  final its = [
    if (_isSkyStream(document)) ExtensionSystem.skystream,
    if (_isCloudStream(document)) ExtensionSystem.cloudstream,
    if (_isNuvio(document)) ExtensionSystem.nuvio,
    if (_isStremio(document)) ExtensionSystem.stremio,
  ];
  return its.length == 1 && its.single != except ? its.single : null;
}

/// The system that [entries], those of the lists [document] names, are for,
/// where that system's own reader takes the document as well.
ExtensionSystem? _systemOfListed(
  Map<String, Object?> document,
  Iterable<Object?> entries,
  ExtensionSystem except,
) {
  final its = _systemOfPlugins(entries);
  final takes = switch (its) {
    ExtensionSystem.skystream => _isSkyStream(document),
    ExtensionSystem.cloudstream => _cloudStreamTakes(document),
    _ => false,
  };
  return takes && its != except ? its : null;
}

/// The system whose a bare list of [entries] is: CloudStream, the only one that
/// takes a list with no document round it. SkyStream's page refuses its own.
ExtensionSystem? _systemOfBareList(
  Iterable<Object?> entries,
  ExtensionSystem except,
) {
  const cloudstream = ExtensionSystem.cloudstream;
  return except != cloudstream && _systemOfPlugins(entries) == cloudstream
      ? cloudstream
      : null;
}

/// SkyStream's rule: a name, an id or a package name, and plugin lists or
/// repositories, all of them texts, and no more than its add follows.
bool _isSkyStream(Map<String, Object?> document) {
  if (document['name'] is! String) return false;
  if (document case {'pluginLists': final List<Object?> lists}
      when lists.any((list) => list is! String)) {
    return false;
  }
  if (document case {'repos': final List<Object?> repos}
      when repos.any((repo) => repo is! String)) {
    return false;
  }
  try {
    final its = parseSkyStreamRepository(document, storedAddress: '');
    return its.pluginLists.length <= kCatalogMaxListsPerRepository &&
        its.repos.toSet().length <= kCatalogMaxRepositoriesPerCollection;
  } on CatalogNotARepository {
    return false;
  }
}

/// CloudStream's rule, and its mark, a manifest's version; without SkyStream's
/// own, a package name or repositories.
bool _isCloudStream(Map<String, Object?> document) =>
    document['manifestVersion'] is num &&
    document['packageName'] == null &&
    document['repos'] == null &&
    _cloudStreamTakes(document);

bool _cloudStreamTakes(Map<String, Object?> document) {
  try {
    final its = parseCloudStreamRepository(document, url: Uri());
    return its.pluginLists.length <= kCatalogMaxListsPerRepository;
  } on CatalogNotARepository {
    return false;
  }
}

/// Nuvio's rule: a name, a version, and a scraper with an id and a file.
bool _isNuvio(Map<String, Object?> document) =>
    NuvioManifest.parse(
      document,
      repositoryUrl: 'https://repository.invalid/manifest.json',
    )?.isValid ??
    false;

/// Stremio's rule is an id or a resource, which others' files have too. A
/// manifest that is meant as one has both, a version and its types.
bool _isStremio(Map<String, Object?> document) {
  if (document['version'] is! String || document['types'] is! List) {
    return false;
  }
  final manifest = StremioManifest.parse(document);
  return manifest != null &&
      manifest.id.isNotEmpty &&
      manifest.resources.isNotEmpty;
}

/// The one system whose plugins [entries] all are, as its own reader reads at
/// least one of them. An entry that names no file is strange to every system,
/// and is passed over, as their readers do.
ExtensionSystem? _systemOfPlugins(Iterable<Object?> entries) {
  ExtensionSystem? all;
  var reads = false;
  for (final entry in entries) {
    if (entry is! Map) continue;
    final url = entry['url'];
    if (url is! String) continue;
    final its = isSkyArchiveAddress(url)
        ? ExtensionSystem.skystream
        : _endsIn(url, '.cs3') && entry['internalName'] is String
        ? ExtensionSystem.cloudstream
        : null;
    if (its == null || all != null && all != its) return null;
    all = its;
    reads =
        reads ||
        (its == ExtensionSystem.skystream
                ? readSkyStreamEntries([entry])
                : parseCloudStreamPlugins([entry]))
            .isNotEmpty;
  }
  return reads ? all : null;
}

/// Whether [url] leads to one of SkyStream's archives, by its file's name: no
/// other system can use one.
bool isSkyArchiveAddress(String url) => _endsIn(url, '.sky');

/// Whether the path of [url] ends in [ending], whatever query or fragment
/// follows it. A scan: a list may name some ten thousand.
bool _endsIn(String url, String ending) {
  var end = url.length;
  for (final mark in const ['?', '#']) {
    final at = url.indexOf(mark);
    if (at >= 0 && at < end) end = at;
  }
  final start = end - ending.length;
  return start > 0 && url.substring(start, end).toLowerCase() == ending;
}

/// The system whose own link [typed] is, by its form: `stremio://`, `nuvio://`,
/// or one that CloudStream shares its repositories by. Null for any other text.
ExtensionSystem? _systemOfLink(String typed) {
  final text = typed.trim();
  if (text.startsWith('stremio://')) return ExtensionSystem.stremio;
  if (text.startsWith('nuvio://')) return ExtensionSystem.nuvio;
  return isCloudStreamShareLink(text) ? ExtensionSystem.cloudstream : null;
}

/// Throws a [CatalogNotARepository] named by [subject] when [typed], what a
/// person adds to [system], is another system's own link, which that system's
/// reader knows by its form. Nothing needs to be fetched to tell.
///
/// It passes one whose own add would refuse it too: `stremio:///detail/movie/…`
/// opens a film in Stremio, and holds no add-on's address. And it passes one
/// that leads both to the same address, as `cloudstreamrepo://a.test/repo.json`
/// does on SkyStream's page, which has always added a repository of its own by
/// such a link: there the file says whose it is.
void refuseLinkOfOtherSystem(
  String typed, {
  required ExtensionSystem system,
  required String subject,
}) {
  final its = _systemOfLink(typed);
  if (its == null || its == system) return;
  final asked = _askedBy(its, typed);
  if (!asked.any(_namesHost)) return;
  if (_askedBy(system, typed).containsAll(asked)) return;
  throw CatalogNotARepository.ofOtherSystem(
    system: system,
    subject: subject,
    otherSystem: its,
  );
}

/// Whether [address] leads to a host on the internet, whose name has a dot. A
/// link that names none, `nuvio://`, is completed to its file's name alone.
bool _namesHost(String address) {
  final host = Uri.tryParse(address)?.host ?? '';
  return host.contains('.') && host != 'manifest.json';
}

/// The addresses an add of [typed] to [system] asks for, by that system's own
/// rules: the one it leads to, or a code's short links. None when it refuses
/// [typed] unasked, as it does another system's link. SkyStream takes any
/// scheme, CloudStream's too.
Set<String> _askedBy(ExtensionSystem system, String typed) {
  final link = _systemOfLink(typed);
  if (link != null &&
      link != system &&
      !(system == ExtensionSystem.skystream &&
          link == ExtensionSystem.cloudstream)) {
    return const {};
  }
  final asked = switch (system) {
    ExtensionSystem.skystream => switch (skyStreamAddressOf(typed)) {
      SkyStreamDirectAddress(:final url) => [url],
      SkyStreamCodeAddress(:final shortLinks) => shortLinks,
      SkyStreamRefusedAddress() => const <String>[],
    },
    ExtensionSystem.cloudstream => cloudStreamAddressesOf(typed),
    ExtensionSystem.nuvio => [ExtensionIds.normalizeNuvioAddress(typed)],
    ExtensionSystem.stremio => [
      if (StremioAddress.looksValid(typed)) StremioAddress.normalize(typed),
    ],
  };
  return {for (final address in asked) address.split('#').first};
}

/// [its], the system a file read at [at] belongs to, when an add of [typed] to
/// that system asks for the same; null when it would ask elsewhere, and so
/// must not be named. [at] holds more than one address for a code that was
/// looked up at each.
ExtensionSystem? ifItsAddReads(
  ExtensionSystem? its,
  String typed, {
  required Set<String> at,
}) => its != null && at.isNotEmpty && _askedBy(its, typed).containsAll(at)
    ? its
    : null;

/// Ends a person's add of [typed], which [error] ended: by naming the system
/// that [files] belong to, where [whichSystem] knows it and its own add would
/// read them ([ifItsAddReads]), else by [error] itself. [files] holds what the
/// add fetched; nothing when it was something else that failed. [stored] is the
/// address the page keeps for [typed], where that is another: the short link a
/// code was found at. An add that was cancelled meanwhile ends as a cancel does.
Future<Never> refuseByItsSystem(
  CatalogNotARepository error,
  AddedFiles files, {
  required String typed,
  String? stored,
  required CallScope scope,
}) async {
  final system = error.system;
  final file = files.document;
  if (file == null || error.fault.code == CatalogFaultCode.webPage) throw error;
  final at = _askedBy(system, stored ?? typed);
  final its = ifItsAddReads(
    await whichSystem(file, lists: files.lists, except: system),
    typed,
    at: at,
  );
  if (scope.isCancelled) {
    // An address in full: of one without its scheme, a label tells all.
    throw ExtensionCancelled(ExtensionId(system, at.first));
  }
  if (its == null) throw error;
  throw CatalogNotARepository.ofOtherSystem(
    system: system,
    subject: error.subject,
    otherSystem: its,
  );
}
