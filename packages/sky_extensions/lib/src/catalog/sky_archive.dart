/// A SkyStream plugin's `.sky` archive, unpacked safely (plan 2H-6; Rulings
/// 2H-7 and 2H-39; Review Focus 2): v2's `_installPluginIsolate`, with its
/// central directory read before the decoder reads an entry, every size
/// bounded there and again by the decoder's own bounds before anything
/// inflates, every name one each platform keeps alike, and each file inflated
/// straight to disk.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show
        ArchiveException,
        ArchiveLimitException,
        InputMemoryStream,
        OutputFileStream,
        ZipDecoder,
        ZipDirectory,
        ZipFileHeader;
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        isReservedProviderName,
        kPlayerProviderNames;

import 'catalog_error.dart';
import 'catalog_fault.dart' show CatalogFaultCode;
import 'catalog_fetcher.dart'
    show
        kSkyArchiveMaxEntries,
        kSkyArchiveMaxUnpackedBytes,
        kSkyPluginJsonMaxBytes;
import '../runtime/extension_worker.dart';
import 'skystream_listing.dart' show isSkyStreamPackageName;

/// The name of the isolate the last archive was unpacked on, for tests:
/// `sky-archive`.
@visibleForTesting
String? debugSkyArchiveUnpackedOn;

/// How many bytes the last archive's entries inflated, its `plugin.json`'s
/// included, for tests: 0 for one refused before anything inflated; null
/// when the worker answered nothing.
@visibleForTesting
int? debugSkyArchiveInflatedBytes;

/// What a `.sky` archive unpacked: the plugin it is, the few fields of its
/// `plugin.json` the catalog keeps, its script's SHA-256, which v2 recorded
/// and never checked (Ruling 2H-7), and the `meta.json` written beside it.
@immutable
final class SkyArchive {
  const SkyArchive({
    required this.packageName,
    required this.name,
    required this.scriptSha256,
    required this.metaJson,
  });

  /// The name the archive gives itself: its `plugin.json`'s `packageName`,
  /// else its `id`.
  final String packageName;

  /// Its `plugin.json`'s `name`, when that is text.
  final String? name;

  /// The SHA-256 of its `plugin.js`, in hex.
  final String scriptSha256;

  /// The `meta.json` written into its folder, whose text the row's details
  /// copy (Ruling 2H-2).
  final String metaJson;
}

/// Unpacks [bytes], a `.sky` archive, into [into], a staging folder, as the
/// plugin [listedName] its repository listed, and writes its `meta.json`,
/// all in a worker isolate, `sky-archive` (Rulings 2H-2, 2H-7 and 2H-39).
/// The bytes go to the worker as a [TransferableTypedData].
///
/// 1. **Its central directory first**, one header at a time and none kept,
///    before the decoder reads an entry:
///    - more than [kSkyArchiveMaxEntries] entries is [CatalogBadArchive];
///    - so is an entry made on Unix with a symbolic link's mode;
///    - so is a name that leaves its folder (absolute, `/…` or a drive's
///      `C:`; holding a `\` or a `..` segment), holds a control character,
///      or has a part longer than 255 UTF-8 bytes, which no common
///      filesystem keeps (Ruling 2H-43);
///    - so is a name some platform reads as another, or cannot keep: one
///      holding a `:`, `<`, `>`, `"`, `|`, `?` or `*`; one with a segment
///      ending in a `.` or a space (`.` itself, the folder, aside); one with
///      a segment Win32 reserves for a device (`CON`, `PRN`, `AUX`, `NUL`,
///      `COM0`-`COM9`, `LPT0`-`LPT9` and the superscript `COM¹²³` and
///      `LPT¹²³`), in any case and with any extension;
///    - so are two entries whose places are one ignoring case, `.` and
///      empty segments; an entry that is a file where another makes it a
///      folder; a file naming the folder itself; and a `meta.json` folder,
///      or anything under one, in any case: the catalog writes that file;
///    - each declared size below 0 or past [kSkyArchiveMaxUnpackedBytes]
///      is `CatalogTooLarge(33554432)`, and so is their sum once it passes
///      it; a `plugin.json` declaring more than [kSkyPluginJsonMaxBytes] is
///      `CatalogTooLarge(1048576)` (Ruling 2H-43).
/// 2. **Then it decodes** (`ZipDecoder`, refusing what it cannot read), and
///    the decoder's own bound for each file, which a zip64 field or a data
///    descriptor may set, is checked as the declared sizes were, before
///    anything inflates.
/// 3. **Its `plugin.json` and `plugin.js`**, before anything is written: an
///    archive without both is [CatalogBadArchive]. Its `plugin.json` past
///    [kSkyPluginJsonMaxBytes] by the decoder's bound is
///    `CatalogTooLarge(1048576)`; within it, inflated bounded by its size,
///    it must be a JSON object whose name
///    (`packageName`, else `id`) is a package name
///    ([isSkyStreamPackageName]) and is [listedName], else
///    [CatalogBadArchive]; which the player doesn't use itself, and whose
///    `version` is absent or a whole number, else [CatalogIncompatible]. A new
///    plugin is refused for a name that only looks like one of the player's
///    ([isReservedProviderName]); one that is [installed] already, for its very
///    name alone, so the others go on being updated.
/// 4. **Every file is inflated straight to disk** under [into], made then,
///    bounded by its size: one that inflates past it or short of it is
///    [CatalogBadArchive], and so is a path the filesystem finds too long
///    (Ruling 2H-43). An archive's own `meta.json` is not written.
/// 5. **Its `meta.json`** (Ruling 2H-2): `plugin.json`'s fields, then the
///    name it resolved to, `packageName`, [repositoryId] and [repositoryUrl],
///    always written, so the plugin's own never stand in for them, and the
///    script's SHA-256 and [at], as `installSha256` and `installSha256At`.
///    Its text is the answer's [SkyArchive.metaJson]; nothing of
///    `plugin.json`'s size is decoded or encoded on the calling isolate.
///
/// A refusal names the plugin, `skystream:<listedName>`. One that fails
/// after it made [into] deletes it, and nothing is ever written outside it.
/// A throw of anything else is [CatalogUnexpected].
Future<SkyArchive> unpackSkyArchive(
  Uint8List bytes, {
  required Directory into,
  required String listedName,
  required String repositoryId,
  required String repositoryUrl,
  required DateTime at,
  bool installed = false,
}) async {
  final subject = ExtensionId(ExtensionSystem.skystream, listedName).label;
  debugSkyArchiveInflatedBytes = null;
  final _Unpacked unpacked;
  try {
    final job = _Job(
      bytes: TransferableTypedData.fromList([bytes]),
      path: into.path,
      listedName: listedName,
      repositoryId: repositoryId,
      repositoryUrl: repositoryUrl,
      at: at.toIso8601String(),
      installed: installed,
    );
    unpacked = await runExtensionWorker(
      () => _unpack(job),
      debugName: 'sky-archive',
    );
  } on Object catch (error) {
    throw CatalogUnexpected(
      system: ExtensionSystem.skystream,
      subject: subject,
      cause: error,
    );
  }
  debugSkyArchiveUnpackedOn = unpacked.isolate;
  debugSkyArchiveInflatedBytes = unpacked.inflated;
  return switch (unpacked) {
    _Archive(:final archive) => archive,
    _BadArchive(:final why, :final code) => throw CatalogBadArchive(
      system: ExtensionSystem.skystream,
      subject: subject,
      cause: why,
      code: code,
    ),
    _TooLarge(:final limit) => throw CatalogTooLarge(
      system: ExtensionSystem.skystream,
      subject: subject,
      limitBytes: limit,
    ),
    _Incompatible(:final why, :final code) => throw CatalogIncompatible(
      system: ExtensionSystem.skystream,
      subject: subject,
      cause: why,
      code: code,
    ),
  };
}

/// What the worker is given: the archive, the staging folder's path, the
/// plugin listed, and `meta.json`'s fields.
final class _Job {
  const _Job({
    required this.bytes,
    required this.path,
    required this.listedName,
    required this.repositoryId,
    required this.repositoryUrl,
    required this.at,
    required this.installed,
  });

  final TransferableTypedData bytes;
  final String path;
  final String listedName;
  final String repositoryId;
  final String repositoryUrl;
  final String at;
  final bool installed;
}

/// What the worker made of an archive, and how many bytes it inflated.
sealed class _Unpacked {
  _Unpacked() : isolate = Isolate.current.debugName;

  final String? isolate;
  int inflated = 0;
}

final class _Archive extends _Unpacked {
  _Archive(this.archive);

  final SkyArchive archive;
}

final class _BadArchive extends _Unpacked {
  _BadArchive(this.why, [this.code = CatalogFaultCode.badDownload]);

  final String why;
  final CatalogFaultCode code;
}

final class _TooLarge extends _Unpacked {
  _TooLarge([this.limit = kSkyArchiveMaxUnpackedBytes]);

  /// The cap that was passed, in bytes.
  final int limit;
}

final class _Incompatible extends _Unpacked {
  _Incompatible(this.why, [this.code = CatalogFaultCode.incompatible]);

  final String why;
  final CatalogFaultCode code;
}

/// The bytes the worker's entries inflated, so far.
final class _Tally {
  int inflated = 0;
}

/// The worker: the archive unpacked into the folder at [_Job.path] as
/// [unpackSkyArchive] says. A refusal is answered; any other throw goes on,
/// after the folder it made is deleted.
_Unpacked _unpack(_Job job) {
  final bytes = job.bytes.materialize().asUint8List();
  final into = Directory(job.path);
  final existed = into.existsSync();
  final tally = _Tally();
  var done = false;
  try {
    final unpacked = _unpackInto(bytes, into, job, tally);
    done = unpacked is _Archive;
    return unpacked..inflated = tally.inflated;
  } on ArchiveLimitException {
    return _BadArchive('an entry is larger than its header says')
      ..inflated = tally.inflated;
  } on ArchiveException {
    return _BadArchive('it cannot be read as a zip archive')
      ..inflated = tally.inflated;
  } on FormatException {
    return _BadArchive('it cannot be read as a zip archive')
      ..inflated = tally.inflated;
  } on RangeError {
    return _BadArchive('it cannot be read as a zip archive')
      ..inflated = tally.inflated;
  } on FileSystemException catch (error) {
    if (!isTooLongForFileSystem(error)) rethrow;
    return _BadArchive("an entry's path is too long for this system")
      ..inflated = tally.inflated;
  } finally {
    if (!done && !existed && into.existsSync()) {
      into.deleteSync(recursive: true);
    }
  }
}

_Unpacked _unpackInto(Uint8List bytes, Directory into, _Job job, _Tally tally) {
  // 1. The central directory, a header at a time and none kept, before the
  // decoder reads an entry.
  final directory = ZipDirectory();
  final places = <_Place>[];
  var count = 0;
  var declared = 0;
  for (final header in directory.headers(
    InputMemoryStream(bytes),
    verify: true,
    files: false,
  )) {
    if (++count > kSkyArchiveMaxEntries) {
      return _BadArchive('it holds more than $kSkyArchiveMaxEntries entries');
    }
    final unix = header.versionMadeBy >> 8 == 3;
    final mode = (header.externalFileAttributes >> 16) & 0xF000;
    if (unix && mode == 0xA000) return _BadArchive('it holds a symbolic link');
    final name = header.filename;
    final refusal = _refusalOf(name);
    if (refusal != null) return _BadArchive(refusal);
    final folder = _isFolder(header);
    final segments = _segmentsOf(name);
    if (segments.isEmpty) {
      if (folder) continue;
      return _BadArchive('an entry names its folder as a file');
    }
    if (_caseless(segments.first) == 'meta.json' &&
        (folder || segments.length > 1)) {
      return _BadArchive('it holds a folder named meta.json');
    }
    final size = header.uncompressedSize;
    if (name == 'plugin.json' && size > kSkyPluginJsonMaxBytes) {
      return _TooLarge(kSkyPluginJsonMaxBytes);
    }
    if (size < 0 || size > kSkyArchiveMaxUnpackedBytes) return _TooLarge();
    declared += size;
    if (declared > kSkyArchiveMaxUnpackedBytes) return _TooLarge();
    places.add((key: segments.map(_caseless).join('\u0000'), folder: folder));
  }
  if (directory.filePosition < 0) {
    return _BadArchive('it cannot be read as a zip archive');
  }
  final clash = _clashOf(places);
  if (clash != null) return _BadArchive(clash);

  // 2. The decoder's own bound for each file, which a zip64 field or a data
  // descriptor may set, checked as the declared sizes were, before anything
  // inflates.
  final archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
  var bound = 0;
  for (final entry in archive) {
    if (!entry.isFile) continue;
    final size = entry.size;
    if (size < 0 || size > kSkyArchiveMaxUnpackedBytes) return _TooLarge();
    bound += size;
    if (bound > kSkyArchiveMaxUnpackedBytes) return _TooLarge();
  }

  // 3. Its plugin.json and plugin.js, before anything is written.
  final pluginFile = archive.find('plugin.json');
  if (pluginFile == null || !pluginFile.isFile) {
    return _BadArchive('it has no plugin.json');
  }
  if (pluginFile.size > kSkyPluginJsonMaxBytes) {
    return _TooLarge(kSkyPluginJsonMaxBytes);
  }
  final scriptFile = archive.find('plugin.js');
  if (scriptFile == null || !scriptFile.isFile) {
    return _BadArchive('it has no plugin.js');
  }
  final Object? manifest;
  try {
    final text = pluginFile.readBytes() ?? Uint8List(0);
    tally.inflated += text.length;
    manifest = jsonDecode(utf8.decode(text));
  } on ArchiveException {
    rethrow;
  } on FormatException {
    return _BadArchive('its plugin.json is not JSON in UTF-8');
  }
  if (manifest is! Map<String, Object?>) {
    return _BadArchive('its plugin.json is not a JSON object');
  }
  final name = manifest['packageName'] ?? manifest['id'];
  if (name is! String || !isSkyStreamPackageName(name)) {
    return _BadArchive('its plugin.json names no package');
  }
  if (name != job.listedName) {
    return _BadArchive(
      'it is another plugin than the one listed',
      CatalogFaultCode.wrongPlugin,
    );
  }
  if (job.installed
      ? kPlayerProviderNames.contains(name)
      : isReservedProviderName(name)) {
    return _Incompatible(
      'it has a name the app uses itself',
      CatalogFaultCode.reservedName,
    );
  }
  final version = manifest['version'];
  if (version != null && version is! int) {
    return _Incompatible('its version is not a whole number');
  }

  // 4. Every file, inflated straight to disk under the staging folder. The
  // decoder names each entry by its central header (archive 4.6.0's
  // `ZipFile.read`), so these are the names step 1 read.
  into.createSync(recursive: true);
  final made = {into.path};
  void make(String folder) {
    if (made.add(folder)) Directory(folder).createSync(recursive: true);
  }

  for (final entry in archive) {
    final segments = _segmentsOf(entry.name);
    if (segments.isEmpty) continue;
    if (segments.length == 1 && _caseless(segments.single) == 'meta.json') {
      // The catalog writes its own, as v2's write overwrote it.
      continue;
    }
    final path = '${into.path}/${segments.join('/')}';
    if (!entry.isFile) {
      make(path);
      continue;
    }
    make(path.substring(0, path.lastIndexOf('/')));
    final size = entry.size;
    final output = OutputFileStream(
      path,
      bufferSize: size < _writeBuffer ? size : _writeBuffer,
    );
    try {
      entry.decompress(output);
    } finally {
      output.closeSync();
    }
    // Its plugin.json inflated in step 3, and is written from there.
    if (!identical(entry, pluginFile)) tally.inflated += output.length;
    entry.clear();
  }

  // 5. Its meta.json.
  final scriptSha256 = _sha256Of(File('${into.path}/plugin.js'));
  final meta = jsonEncode({
    ...manifest,
    'packageName': name,
    'repositoryId': job.repositoryId,
    'repositoryUrl': job.repositoryUrl,
    'installSha256': scriptSha256,
    'installSha256At': job.at,
  });
  File('${into.path}/meta.json').writeAsStringSync(meta);
  final shown = manifest['name'];
  return _Archive(
    SkyArchive(
      packageName: name,
      name: shown is String ? shown : null,
      scriptSha256: scriptSha256,
      metaJson: meta,
    ),
  );
}

/// The most a file's write holds before it goes to disk: 64 KiB.
const int _writeBuffer = 64 * 1024;

/// One entry's place, as each platform keeps it: its segments, folded to one
/// case and joined by U+0000, which no name holds; and whether it is a
/// folder.
typedef _Place = ({String key, bool folder});

/// Why [places] cannot all be kept, or null: two that are one, or a file
/// that another makes a folder. Sorted by key, an entry's places under a
/// file come straight after the file's, as U+0000 sorts first.
String? _clashOf(List<_Place> places) {
  places.sort((a, b) => a.key.compareTo(b.key));
  for (var i = 0; i + 1 < places.length; i++) {
    final here = places[i];
    final next = places[i + 1];
    if (here.key == next.key) {
      return here.folder == next.folder
          ? 'two entries are one place, ignoring case'
          : 'an entry is both a file and a folder';
    }
    if (!here.folder && next.key.startsWith('${here.key}\u0000')) {
      return 'an entry is both a file and a folder';
    }
  }
  return null;
}

/// Whether the decoder reads [header] as a folder: archive 4.6.0's rule
/// (`ZipDecoder`), a name ending in `/`, or a folder's attributes on DOS
/// (`0x10`) or on Unix (`0x4000`). A name ending in `\` is refused before.
bool _isFolder(ZipFileHeader header) {
  final host = header.versionMadeBy >> 8;
  final attributes = header.externalFileAttributes;
  return header.filename.endsWith('/') ||
      (host == 0 && attributes & 0x10 != 0) ||
      (host == 3 && (attributes >> 16) & 0xF000 == 0x4000);
}

/// [name]'s segments, the empty ones and `.` dropped: the place it names
/// under its folder, on every platform.
List<String> _segmentsOf(String name) => [
  for (final segment in name.split('/'))
    if (segment.isNotEmpty && segment != '.') segment,
];

/// [text] in one case: upper, then lower, so `ſ`, `ı` and the Kelvin sign
/// fold with the letters a case-insensitive volume takes them for.
String _caseless(String text) => text.toUpperCase().toLowerCase();

const String _outside = 'an entry names a place outside its folder';
const String _unportable = 'an entry has a name some systems cannot keep';

/// Why the entry name [name] is refused, or null.
///
/// - **Outside its folder:** absolute (`/…`, or a drive's `C:`), holding a
///   `\`, or a `..` segment.
/// - **A control character** anywhere.
/// - **Not portable:** a `:`, `<`, `>`, `"`, `|`, `?` or `*` anywhere; a
///   segment ending in `.` or a space, but `.` itself; a segment Win32
///   reserves for a device ([_isReserved]).
/// - **Too long:** a segment of more than 255 UTF-8 bytes, which no common
///   filesystem keeps as one name (Ruling 2H-43).
String? _refusalOf(String name) {
  if (name.startsWith('/')) return _outside;
  if (name.length >= 2 &&
      _isLetter(name.codeUnitAt(0)) &&
      name.codeUnitAt(1) == 0x3A) {
    return _outside;
  }
  for (var i = 0; i < name.length; i++) {
    final unit = name.codeUnitAt(i);
    if (unit == 0x5C) return _outside;
    if (unit < 0x20 || unit == 0x7F) {
      return "an entry's name holds a control character";
    }
  }
  final segments = name.split('/');
  if (segments.contains('..')) return _outside;
  for (var i = 0; i < name.length; i++) {
    if (_unportableUnits.contains(name.codeUnitAt(i))) return _unportable;
  }
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.') continue;
    final last = segment.codeUnitAt(segment.length - 1);
    if (last == 0x2E || last == 0x20) return _unportable;
    if (_isReserved(segment)) return _unportable;
    if (_utf8Length(segment) > 255) {
      return 'an entry has a name part longer than 255 bytes';
    }
  }
  return null;
}

/// How many bytes [text] takes in UTF-8, a lone surrogate as U+FFFD's three.
int _utf8Length(String text) {
  var length = 0;
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit < 0x80) {
      length += 1;
    } else if (unit < 0x800) {
      length += 2;
    } else if (unit >= 0xD800 &&
        unit <= 0xDBFF &&
        i + 1 < text.length &&
        text.codeUnitAt(i + 1) & 0xFC00 == 0xDC00) {
      length += 4;
      i++;
    } else {
      length += 3;
    }
  }
  return length;
}

/// Whether [error] is the filesystem refusing a name or a path as too long
/// on [operatingSystem], a `Platform.operatingSystem` name, this system's
/// unless a test names another: `ENAMETOOLONG`, 63 on Apple's systems and
/// 36 on Linux and Android; on Windows, `ERROR_FILENAME_EXCED_RANGE`, 206,
/// or `ERROR_PATH_NOT_FOUND`, 3, for a path ([FileSystemException.path]) of
/// [_windowsMaxPath] characters or more, as Windows answers a path too long
/// to make (Ruling 2H-84). A 3 for a shorter path is a folder missing, and
/// stays unexpected.
@visibleForTesting
bool isTooLongForFileSystem(
  FileSystemException error, {
  String? operatingSystem,
}) {
  final code = error.osError?.errorCode;
  if (code == null) return false;
  return switch (operatingSystem ?? Platform.operatingSystem) {
    'windows' =>
      code == 206 ||
          (code == 3 && (error.path?.length ?? 0) >= _windowsMaxPath),
    'macos' || 'ios' => code == 63,
    _ => code == 36,
  };
}

/// Windows' `MAX_PATH`, 260 characters with the null that ends a path: one
/// of 260 characters or more is past it, and Win32 makes it only with a
/// long-path prefix.
const int _windowsMaxPath = 260;

/// `:`, `<`, `>`, `"`, `|`, `?` and `*`: what Win32 keeps out of a name, or
/// reads as a stream (`:`).
const Set<int> _unportableUnits = {0x3A, 0x3C, 0x3E, 0x22, 0x7C, 0x3F, 0x2A};

/// Whether Win32 reads [segment] as a device: its part before the first `.`,
/// its trailing spaces dropped, is `CON`, `PRN`, `AUX` or `NUL`, or `COM` or
/// `LPT` and a digit or `¹`, `²` or `³`, in any case.
bool _isReserved(String segment) {
  final dot = segment.indexOf('.');
  var end = dot < 0 ? segment.length : dot;
  while (end > 0 && segment.codeUnitAt(end - 1) == 0x20) {
    end--;
  }
  final base = _upperAscii(segment.substring(0, end));
  if (base.length == 3) {
    return const {'CON', 'PRN', 'AUX', 'NUL'}.contains(base);
  }
  if (base.length != 4) return false;
  final stem = base.substring(0, 3);
  final unit = base.codeUnitAt(3);
  return (stem == 'COM' || stem == 'LPT') &&
      ((unit >= 0x30 && unit <= 0x39) ||
          unit == 0xB9 ||
          unit == 0xB2 ||
          unit == 0xB3);
}

/// [text] with its ASCII letters in upper case, and nothing else changed.
String _upperAscii(String text) => String.fromCharCodes([
  for (final unit in text.codeUnits)
    unit >= 0x61 && unit <= 0x7A ? unit - 0x20 : unit,
]);

bool _isLetter(int unit) =>
    (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);

/// The SHA-256 of [file], in hex, read 64 KiB at a time.
String _sha256Of(File file) {
  Digest? digest;
  final sink = sha256.startChunkedConversion(
    ChunkedConversionSink<Digest>.withCallback(
      (digests) => digest = digests.single,
    ),
  );
  final handle = file.openSync();
  try {
    final chunk = Uint8List(_writeBuffer);
    for (
      var got = handle.readIntoSync(chunk);
      got > 0;
      got = handle.readIntoSync(chunk)
    ) {
      sink.add(Uint8List.sublistView(chunk, 0, got));
    }
  } finally {
    handle.closeSync();
  }
  sink.close();
  return digest.toString();
}
