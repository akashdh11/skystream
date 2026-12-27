/// The compatibility set's fetch (plan 2K, Ruling 2K-5): the pinned files
/// downloaded into a folder of their own, each checked against its pin, with
/// `fetched.json` beside them saying what came of each. And the current
/// entries, read as pins for a person to review.
///
/// A CloudStream plugin's version is its pin. `builds` is force-pushed at
/// every build, so a plugin's file can change under the same version: a file
/// whose bytes match the listing's own size and hash is kept as rebuilt, not
/// failed (Review Focus 1). A listing at another version has moved on, and
/// nothing of it is kept.
///
/// Nothing here holds an address: a [RawAddress] builds each from the pins'
/// repositories, refs and paths, and the listing's entries name their own
/// files. A row's reason is a fixed phrase, a host or an error's type, never
/// an error's message, which can hold an address (Ruling 2K-2).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha1, sha256;
import 'package:path/path.dart' as p;

import 'compat_pins.dart';

/// The file a fetch writes beside the files it keeps: what came of each pin.
const String fetchedFileName = 'fetched.json';

/// A CloudStream row's system.
const String cloudStreamSystem = 'cloudstream';

/// The Nuvio template's row's system.
const String nuvioSystem = 'nuvio';

/// The most a fetch reads of one file (Ruling 2K-5).
const int _maxBytes = 32 * 1024 * 1024;

/// How long a fetch waits on a host for one file. Each wait that runs out
/// fails the row the file is for, naming the host and `TimeoutException`:
/// - [answer]: from asking for the file to its answer, connecting included.
///   Past it, the row's reason is
///   `could not reach <host> (TimeoutException)`;
/// - [gap]: between two pieces of the file as it comes;
/// - [file], the whole-file deadline: from asking for the file to its last
///   byte. A host that trickles the file, each piece inside [gap], is cut
///   off here all the same.
///
/// Past [gap] or [file] while the file comes, the row's reason is
/// `could not read from <host> (TimeoutException)`. A test shortens the
/// bounds.
final class FetchPatience {
  const FetchPatience({
    this.answer = const Duration(seconds: 60),
    this.gap = const Duration(seconds: 60),
    this.file = const Duration(minutes: 2),
  });

  /// The wait for an answer, connecting included.
  final Duration answer;

  /// The wait between two pieces of a file.
  final Duration gap;

  /// The whole-file deadline, from asking to the last byte.
  final Duration file;
}

/// The branches `pin` reads besides the listing's (Ruling 2K-5): the source
/// CloudStream's builds are made from, and the Nuvio template's.
const String _sourceBranch = 'master';
const String _templateBranch = 'template';

// A row's fixed phrases.
const String _rebuiltNote = 'rebuilt at the same version';
const String _movedOnNote = 'moved on: re-pin';
const String _goneNote = 'gone from the listing';
const String _unreadableListing = 'unreadable listing';
const String _unreadableEntry = 'unreadable listing entry';
const String _tooLarge = 'larger than 32 MiB';
const String _corrupt = 'size or hash matches neither the pin nor the listing';
const String _templateDiffers = 'size or blob differs from the pin';

/// What came of one pin.
enum FetchState {
  /// Its bytes match its pin. The file is kept.
  pinned,

  /// The listing gives the pinned version, but a later build of it: its
  /// bytes match the listing's own size and hash, not the pin's. The file is
  /// kept (Review Focus 1).
  rebuilt,

  /// The listing gives another version. Nothing is kept: a person re-pins.
  movedOn,

  /// The listing no longer names it.
  missing,

  /// It could not be fetched, or its bytes match neither its pin nor the
  /// listing. Nothing is kept.
  failed,
}

/// One pin's line in `fetched.json`.
final class FetchedRow {
  const FetchedRow({
    required this.system,
    required this.name,
    required this.state,
    this.version,
    this.file,
    this.size,
    this.hash,
    this.reason,
  });

  /// [cloudStreamSystem] or [nuvioSystem].
  final String system;

  /// The plugin's `internalName`, or the template's path.
  final String name;

  final FetchState state;

  /// The version the listing gives the plugin: the pinned one for a pinned,
  /// rebuilt or failed row, the other one for a moved-on row. Null when the
  /// listing gave none, and for the template.
  final int? version;

  /// The kept file's name in the folder: only for a pinned or rebuilt row.
  final String? file;

  /// The size in bytes of what was fetched.
  final int? size;

  /// The SHA-256 (CloudStream) or the git blob SHA-1 (Nuvio) of what was
  /// fetched, in lower-case hex.
  final String? hash;

  /// A fixed phrase, a host or an error's type: why the row is not pinned.
  final String? reason;

  /// The row as `fetched.json` holds it, without its null fields.
  Map<String, Object?> toJson() => {
    'system': system,
    'name': name,
    'state': state.name,
    'version': ?version,
    'file': ?file,
    'size': ?size,
    'hash': ?hash,
    'reason': ?reason,
  };
}

/// A fetched set: `fetched.json`, which names the files a fetch kept beside
/// it.
final class FetchedSet {
  const FetchedSet(this.fetchedAt, this.rows);

  /// When the fetch ran, in UTC.
  final DateTime fetchedAt;

  /// One row per pin: the CloudStream plugins in the pins' order, then the
  /// Nuvio template.
  final List<FetchedRow> rows;

  /// Whether every row is pinned or rebuilt: the fetch's exit 0.
  bool get ok => rows.every(
    (row) => row.state == FetchState.pinned || row.state == FetchState.rebuilt,
  );

  /// Reads `fetched.json` from [json], as [toJson] writes it. It throws a
  /// [FormatException] for anything else, and for a row whose file is not a
  /// plain name in the set's folder.
  static FetchedSet parse(String json) {
    final Object? doc;
    try {
      doc = jsonDecode(json);
    } on FormatException {
      throw const FormatException('fetched.json is not JSON.');
    }
    if (doc is! Map<String, Object?>) {
      throw const FormatException(
        'fetched.json must hold an object of fetchedAt and rows.',
      );
    }
    final at = doc['fetchedAt'];
    final fetchedAt = at is String ? DateTime.tryParse(at) : null;
    if (fetchedAt == null) {
      throw const FormatException('fetched.json: fetchedAt must be a time.');
    }
    final rows = doc['rows'];
    if (rows is! List<Object?>) {
      throw const FormatException('fetched.json: rows must be a list.');
    }
    return FetchedSet(
      fetchedAt,
      List.unmodifiable([for (final (i, row) in rows.indexed) _rowOf(row, i)]),
    );
  }

  /// The set as `fetched.json` holds it.
  String toJson() =>
      '${const JsonEncoder.withIndent('  ').convert({
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
        'rows': [for (final row in rows) row.toJson()],
      })}\n';
}

/// A file's name in a set's folder: no folder of its own, and not `.` or
/// `..`.
final _plainName = RegExp(r'^(?!\.\.?$)[^/\\]+$');

/// Row [i] of `fetched.json`, read from [json].
FetchedRow _rowOf(Object? json, int i) {
  final where = 'fetched.json: row $i';
  if (json is! Map<String, Object?>) {
    throw FormatException('$where must be an object.');
  }
  final fields = json;
  String text(String key) {
    final value = fields[key];
    if (value is String && value.isNotEmpty) return value;
    throw FormatException('$where: $key must be text.');
  }

  String? maybeText(String key) => fields[key] == null ? null : text(key);
  int? maybeWhole(String key) {
    final value = fields[key];
    if (value == null) return null;
    if (value is int && value >= 0) return value;
    throw FormatException('$where: $key must be a whole number.');
  }

  final state = FetchState.values.asNameMap()[fields['state']];
  if (state == null) {
    throw FormatException(
      '$where: state must be one of '
      '${FetchState.values.map((s) => s.name).join(', ')}.',
    );
  }
  final file = maybeText('file');
  if (file != null && !_plainName.hasMatch(file)) {
    throw FormatException('$where: file must be a plain file name.');
  }
  return FetchedRow(
    system: text('system'),
    name: text('name'),
    state: state,
    version: maybeWhole('version'),
    file: file,
    size: maybeWhole('size'),
    hash: maybeText('hash'),
    reason: maybeText('reason'),
  );
}

/// Where a repository's file is:
/// `raw.githubusercontent.com/<repository>/<ref>/<path>`, unless a test says
/// else.
typedef RawAddress = Uri Function(String repository, String ref, String path);

/// Why [fetchSet] would not work in its folder: the folder holds something a
/// fetched set does not. Nothing was written, and no host was asked.
final class RefusedFolder implements Exception {
  const RefusedFolder(this.path, this.why);

  /// The folder.
  final String path;

  /// What is wrong with it.
  final String why;

  @override
  String toString() => 'RefusedFolder: $path: $why';
}

/// Why the current entries could not be read: a host that could not be
/// reached or gave no answer, an answer that is not a listing, or a pinned
/// plugin gone from it. Its message is fixed phrases, hosts and names, never
/// an error's message.
final class CompatFailure implements Exception {
  const CompatFailure(this.message);

  final String message;

  @override
  String toString() => 'CompatFailure: $message';
}

/// The SHA-1 git names [bytes] by as a blob, in lower-case hex:
/// `sha1("blob <size>\0" + bytes)`.
String gitBlobHash(List<int> bytes) {
  final header = ascii.encode('blob ${bytes.length}\x00');
  final blob = Uint8List(header.length + bytes.length)
    ..setAll(0, header)
    ..setAll(header.length, bytes);
  return '${sha1.convert(blob)}';
}

/// Fetches [pins]' files into [out], checks each against its pin, and writes
/// `fetched.json` beside them, flat (Ruling 2K-5).
///
/// - [out] may be missing, empty, or hold a fetched set: a `fetched.json` and
///   the files it names. Any other folder is refused with a [RefusedFolder]
///   before anything is written or asked. An earlier fetch's files are
///   deleted first, so no stale copy outlives a failed fetch.
/// - The CloudStream listing is read live, at the pins' ref, through [raw].
///   A pinned plugin it no longer names is missing, and one at another
///   version has moved on. At the pinned version, the entry's `url` is
///   downloaded, at most 32 MiB, into `<internalName>.cs3.part`. Bytes that
///   match the pin are pinned and bytes that match only the listing's own
///   size and hash are rebuilt: either is kept as `<internalName>.cs3`. Any
///   other bytes are failed.
/// - The Nuvio template is downloaded at its pinned commit, never a branch,
///   and checked by its size and git blob hash. Kept, it is named by its
///   path's last segment.
/// - A host that cannot be reached, answers with a status other than 200,
///   breaks off, or keeps a file waiting past one of [patience]'s bounds
///   (the whole-file deadline among them) fails each row that needs it,
///   naming the host. Every part file is deleted, kept or not.
///
/// The fetch is [FetchedSet.ok] when every row is pinned or rebuilt.
Future<FetchedSet> fetchSet(
  CompatPins pins,
  Directory out, {
  required RawAddress raw,
  required HttpClient client,
  FetchPatience patience = const FetchPatience(),
}) async {
  final earlier = _earlierFiles(out);
  out.createSync(recursive: true);
  for (final file in earlier) {
    file.deleteSync();
  }
  final rows = <FetchedRow>[];
  List<Object?>? listing;
  String? unlisted;
  try {
    listing = await _fetchListing(
      client,
      raw(pins.cloudStreamRepository, pins.listingRef, pins.listingPath),
      patience,
    );
  } on CompatFailure catch (failure) {
    unlisted = failure.message;
  }
  for (final pin in pins.plugins) {
    rows.add(
      listing == null
          ? FetchedRow(
              system: cloudStreamSystem,
              name: pin.internalName,
              state: FetchState.failed,
              reason: unlisted,
            )
          : await _fetchPlugin(pin, listing, out, client, patience),
    );
  }
  rows.add(await _fetchTemplate(pins, out, raw, client, patience));
  final set = FetchedSet(DateTime.now().toUtc(), List.unmodifiable(rows));
  final part = File(p.join(out.path, '$fetchedFileName.part'));
  try {
    part.writeAsStringSync(set.toJson(), flush: true);
    part.renameSync(p.join(out.path, fetchedFileName));
  } finally {
    if (part.existsSync()) part.deleteSync();
  }
  return set;
}

/// The current entries of [pins]' plugins and template, as pins for a person
/// to review (Ruling 2K-5): the heads of the listing's ref, `master` and the
/// template's branch from [head], the listing read at the head of its ref,
/// and the template read at the head of its branch, for its size and blob.
///
/// It throws a [CompatFailure] when a head is not a commit, when a host
/// cannot be reached, gives no listing or keeps a file waiting past one of
/// [patience]'s bounds, and when the listing no longer names a pinned plugin,
/// or names it unreadably. A pin's plugins stay in its order. How long a head
/// may take is [head]'s to bound.
Future<CompatPins> currentPins(
  CompatPins pins, {
  required RawAddress raw,
  required HttpClient client,
  required Future<String> Function(String repository, String ref) head,
  FetchPatience patience = const FetchPatience(),
}) async {
  Future<String> commitOf(String repository, String ref) async {
    final commit = await head(repository, ref);
    if (!_commit.hasMatch(commit)) {
      throw CompatFailure('no commit at the head of $ref in $repository');
    }
    return commit;
  }

  final builds = await commitOf(pins.cloudStreamRepository, pins.listingRef);
  final master = await commitOf(pins.cloudStreamRepository, _sourceBranch);
  final template = await commitOf(pins.nuvioRepository, _templateBranch);
  final listing = await _fetchListing(
    client,
    raw(pins.cloudStreamRepository, builds, pins.listingPath),
    patience,
  );
  final plugins = <CloudStreamPin>[];
  final gone = <String>[];
  for (final pin in pins.plugins) {
    final entry = _entryFor(listing, pin.internalName);
    if (entry == null) {
      gone.add(pin.internalName);
      continue;
    }
    final version = entry['version'];
    final fileSize = entry['fileSize'];
    final hash = _listedSha256(entry['fileHash']);
    if (version is! int || fileSize is! int || hash == null) {
      throw CompatFailure('$_unreadableEntry: ${pin.internalName}');
    }
    plugins.add(
      CloudStreamPin(
        internalName: pin.internalName,
        version: version,
        fileSize: fileSize,
        sha256: hash,
      ),
    );
  }
  if (gone.isNotEmpty) throw CompatFailure('$_goneNote: ${gone.join(', ')}');
  final uri = raw(pins.nuvioRepository, template, pins.nuvioPath);
  final bytes = await _download(client, uri, patience);
  return CompatPins(
    cloudStreamRepository: pins.cloudStreamRepository,
    listingRef: pins.listingRef,
    listingPath: pins.listingPath,
    buildsCommit: builds,
    masterCommit: master,
    plugins: List.unmodifiable(plugins),
    nuvioRepository: pins.nuvioRepository,
    nuvioCommit: template,
    nuvioPath: pins.nuvioPath,
    nuvioSize: bytes.length,
    nuvioBlob: gitBlobHash(bytes),
  );
}

final _commit = RegExp(r'^[0-9a-f]{40}$');
final _listedHash = RegExp(r'^sha256-([0-9a-fA-F]{64})$');

/// An earlier fetch's files in [out], the named files first and its
/// `fetched.json` last: none for a missing or empty folder. It throws a
/// [RefusedFolder] for a folder that holds anything else, reading nothing
/// but the folder and its `fetched.json`.
List<File> _earlierFiles(Directory out) {
  switch (FileSystemEntity.typeSync(out.path)) {
    case FileSystemEntityType.notFound:
      return const [];
    case FileSystemEntityType.directory:
      break;
    default:
      throw RefusedFolder(out.path, 'it is not a folder');
  }
  final entries = {
    for (final entity in out.listSync(followLinks: false))
      p.basename(entity.path): entity,
  };
  if (entries.isEmpty) return const [];
  final manifest = entries[fetchedFileName];
  if (manifest is! File) {
    throw RefusedFolder(
      out.path,
      'it holds ${_sorted(entries.keys)}, and no $fetchedFileName',
    );
  }
  final FetchedSet earlier;
  try {
    earlier = FetchedSet.parse(manifest.readAsStringSync());
  } on FormatException {
    throw RefusedFolder(out.path, "its $fetchedFileName is not a set's");
  } on FileSystemException {
    throw RefusedFolder(out.path, 'its $fetchedFileName cannot be read');
  }
  final named = {for (final row in earlier.rows) ?row.file};
  final strangers = [
    for (final MapEntry(key: name, value: entity) in entries.entries)
      if (name != fetchedFileName && (entity is! File || !named.contains(name)))
        name,
  ];
  if (strangers.isNotEmpty) {
    throw RefusedFolder(
      out.path,
      'it holds what its $fetchedFileName does not name: '
      '${_sorted(strangers)}',
    );
  }
  return [
    for (final MapEntry(key: name, value: entity) in entries.entries)
      if (name != fetchedFileName) entity as File,
    manifest,
  ];
}

String _sorted(Iterable<String> names) => (names.toList()..sort()).join(', ');

/// The listing at [uri]: a list of entries.
Future<List<Object?>> _fetchListing(
  HttpClient client,
  Uri uri,
  FetchPatience patience,
) async {
  final bytes = await _download(client, uri, patience);
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const CompatFailure(_unreadableListing);
  }
  if (json is! List<Object?>) throw const CompatFailure(_unreadableListing);
  return json;
}

/// [pin]'s row, judged against [listing], its file kept in [out] when its
/// bytes match the pin or the listing.
Future<FetchedRow> _fetchPlugin(
  CloudStreamPin pin,
  List<Object?> listing,
  Directory out,
  HttpClient client,
  FetchPatience patience,
) async {
  FetchedRow row(
    FetchState state, {
    int? version,
    String? file,
    int? size,
    String? hash,
    String? reason,
  }) => FetchedRow(
    system: cloudStreamSystem,
    name: pin.internalName,
    state: state,
    version: version,
    file: file,
    size: size,
    hash: hash,
    reason: reason,
  );

  final entry = _entryFor(listing, pin.internalName);
  if (entry == null) return row(FetchState.missing, reason: _goneNote);
  final version = entry['version'];
  if (version is! int) return row(FetchState.failed, reason: _unreadableEntry);
  if (version != pin.version) {
    return row(FetchState.movedOn, version: version, reason: _movedOnNote);
  }
  final url = _webAddress(entry['url']);
  if (url == null) {
    return row(FetchState.failed, version: version, reason: _unreadableEntry);
  }
  final listedSize = entry['fileSize'];
  final listedHash = _listedSha256(entry['fileHash']);
  final name = '${pin.internalName}.cs3';
  final part = File(p.join(out.path, '$name.part'));
  try {
    final bytes = await _download(client, url, patience, part: part);
    final hash = '${sha256.convert(bytes)}';
    final FetchState state;
    if (bytes.length == pin.fileSize && hash == pin.sha256) {
      state = FetchState.pinned;
    } else if (bytes.length == listedSize && hash == listedHash) {
      state = FetchState.rebuilt;
    } else {
      return row(
        FetchState.failed,
        version: version,
        size: bytes.length,
        hash: hash,
        reason: _corrupt,
      );
    }
    part.renameSync(p.join(out.path, name));
    return row(
      state,
      version: version,
      file: name,
      size: bytes.length,
      hash: hash,
      reason: state == FetchState.rebuilt ? _rebuiltNote : null,
    );
  } on CompatFailure catch (failure) {
    return row(FetchState.failed, version: version, reason: failure.message);
  } finally {
    if (part.existsSync()) part.deleteSync();
  }
}

/// The Nuvio template's row: fetched at its pinned commit, and kept in [out]
/// when its size and blob match the pin.
Future<FetchedRow> _fetchTemplate(
  CompatPins pins,
  Directory out,
  RawAddress raw,
  HttpClient client,
  FetchPatience patience,
) async {
  FetchedRow row(
    FetchState state, {
    String? file,
    int? size,
    String? hash,
    String? reason,
  }) => FetchedRow(
    system: nuvioSystem,
    name: pins.nuvioPath,
    state: state,
    file: file,
    size: size,
    hash: hash,
    reason: reason,
  );

  final uri = raw(pins.nuvioRepository, pins.nuvioCommit, pins.nuvioPath);
  final name = p.posix.basename(pins.nuvioPath);
  final part = File(p.join(out.path, '$name.part'));
  try {
    final bytes = await _download(client, uri, patience, part: part);
    final blob = gitBlobHash(bytes);
    if (bytes.length != pins.nuvioSize || blob != pins.nuvioBlob) {
      return row(
        FetchState.failed,
        size: bytes.length,
        hash: blob,
        reason: _templateDiffers,
      );
    }
    part.renameSync(p.join(out.path, name));
    return row(FetchState.pinned, file: name, size: bytes.length, hash: blob);
  } on CompatFailure catch (failure) {
    return row(FetchState.failed, reason: failure.message);
  } finally {
    if (part.existsSync()) part.deleteSync();
  }
}

/// The first entry of [listing] whose `internalName` is [name].
Map<String, Object?>? _entryFor(List<Object?> listing, String name) {
  for (final entry in listing) {
    if (entry is Map<String, Object?> && entry['internalName'] == name) {
      return entry;
    }
  }
  return null;
}

/// The SHA-256 a listing's `fileHash` gives, `sha256-<hex>`, in lower case:
/// null for anything else.
String? _listedSha256(Object? fileHash) => fileHash is String
    ? _listedHash.firstMatch(fileHash)?.group(1)?.toLowerCase()
    : null;

/// [value] as an http or https address with a host, or null.
Uri? _webAddress(Object? value) {
  final uri = value is String ? Uri.tryParse(value) : null;
  return uri != null &&
          (uri.isScheme('https') || uri.isScheme('http')) &&
          uri.host.isNotEmpty
      ? uri
      : null;
}

/// The file at [uri], whole, also written to [part] as it comes when given,
/// within [patience]'s bounds: [FetchPatience.answer] for its answer, and
/// [FetchPatience.gap] between its pieces, all inside the whole-file deadline,
/// [FetchPatience.file], counted from the asking. It throws a
/// [CompatFailure] naming the host for a host that cannot be reached, a
/// status other than 200, a file larger than 32 MiB, and a file that breaks
/// off or runs past a bound.
Future<Uint8List> _download(
  HttpClient client,
  Uri uri,
  FetchPatience patience, {
  File? part,
}) async {
  final asked = Stopwatch()..start();
  final response = await _open(
    client,
    uri,
    patience.answer < patience.file ? patience.answer : patience.file,
  );
  return _read(
    response,
    uri,
    gap: patience.gap,
    left: patience.file - asked.elapsed,
    part: part,
  );
}

/// The answer to a GET of [uri], once its status is 200, waited for [wait],
/// connecting included. It throws a [CompatFailure] naming the host for a
/// host that cannot be reached or answers too late, and for any other
/// status.
Future<HttpClientResponse> _open(
  HttpClient client,
  Uri uri,
  Duration wait,
) async {
  HttpClientRequest? request;
  Future<HttpClientResponse> ask() async {
    final asking = request = await client.getUrl(uri);
    return asking.close();
  }

  final HttpClientResponse response;
  try {
    response = await ask().timeout(wait);
  } on Exception catch (e) {
    request?.abort();
    throw CompatFailure('could not reach ${uri.host} (${e.runtimeType})');
  }
  if (response.statusCode != HttpStatus.ok) {
    await response.listen(null).cancel();
    throw CompatFailure('HTTP ${response.statusCode} from ${uri.host}');
  }
  return response;
}

/// [response]'s body, at most 32 MiB, also written to [part] as it comes
/// when given: each piece within [gap] of the last, and the whole within
/// [left]. It throws a [CompatFailure] for a larger body, and for one that
/// breaks off or runs past either bound.
Future<Uint8List> _read(
  HttpClientResponse response,
  Uri uri, {
  required Duration gap,
  required Duration left,
  File? part,
}) async {
  final bytes = BytesBuilder(copy: false);
  final sink = part?.openWrite();
  final done = Completer<void>();
  void end([Object? error]) {
    if (done.isCompleted) return;
    if (error == null) {
      done.complete();
    } else {
      done.completeError(error);
    }
  }

  final deadline = Timer(
    left,
    () => end(TimeoutException('the whole file', left)),
  );
  final subscription = response
      .timeout(gap)
      .listen(
        (chunk) {
          if (done.isCompleted) return;
          bytes.add(chunk);
          if (bytes.length > _maxBytes) {
            end(const CompatFailure(_tooLarge));
            return;
          }
          sink?.add(chunk);
        },
        onError: (Object error) => end(error),
        onDone: end,
        cancelOnError: true,
      );
  try {
    await done.future;
  } on CompatFailure {
    rethrow;
  } on Exception catch (e) {
    throw CompatFailure('could not read from ${uri.host} (${e.runtimeType})');
  } finally {
    deadline.cancel();
    await subscription.cancel();
    await sink?.close();
  }
  return bytes.takeBytes();
}
