/// A SkyStream plugin as the runtime runs it (plan 2D-12): its `plugin.js`
/// and its manifest, read from the plugin's folder, or named by its folder and
/// read there at its first load (plan 2H-5, Ruling 2H-2).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, kPlayerProviderNames;
import 'package:sky_data/sky_data.dart' show ExtensionPluginRecord;

import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_worker.dart';
import 'skystream_models.dart';
import 'skystream_plugin_path.dart';

/// The isolate a folder source's `plugin.js` is read and decoded on
/// ([SkyStreamPluginSource.loadScript]).
const String _scriptIsolate = 'skystream-script';

/// The isolate [SkyStreamPluginSource.readAll] decodes the rows' details on.
const String _sourcesIsolate = 'skystream-sources';

/// One SkyStream plugin's code and manifest: what [SkyStreamRuntime] registers
/// and its providers wrap. Reading it evaluates nothing (Ruling 2D-14).
///
/// Its code is either [script], held as text, or its [folder]'s `plugin.js`,
/// which [loadScript] reads when the pool first loads one of its namespaces
/// and which the source never keeps (Ruling 2H-2): what the join registers
/// for every installed plugin holds none of their code.
@immutable
final class SkyStreamPluginSource {
  /// A plugin [packageName] at [version], whose manifest is [manifest] and
  /// whose code is [script]. [customBaseUrl] is the person's own base URL for
  /// it, which replaces the manifest's in its providers' wrappers.
  /// [manifestKey] is the manifest's key when the caller has made it
  /// ([SkyStreamPluginSource.manifestKey]).
  SkyStreamPluginSource({
    required this.packageName,
    required this.version,
    required Map<String, Object?> manifest,
    required String this.script,
    this.customBaseUrl,
    String? manifestKey,
  }) : folder = null,
       manifest = Map.unmodifiable(manifest),
       _givenKey = manifestKey;

  /// A plugin [packageName] at [version], whose manifest is [manifest] and
  /// whose code is the `plugin.js` in [folder], read by [loadScript] and not
  /// before. [customBaseUrl] and [manifestKey] are as the default constructor
  /// takes them.
  SkyStreamPluginSource.inFolder({
    required this.packageName,
    required this.version,
    required Map<String, Object?> manifest,
    required Directory this.folder,
    this.customBaseUrl,
    String? manifestKey,
  }) : script = null,
       manifest = Map.unmodifiable(manifest),
       _givenKey = manifestKey;

  /// Reads the plugin in [pluginFolder], as bytes, decoded off the calling
  /// isolate (Review Focus 5): its `plugin.js`, and its manifest. [customBaseUrl]
  /// is kept as given.
  ///
  /// **The manifest** is `meta.json` when the folder has one, and `plugin.json`
  /// only when it does not, in v2's listing order (Ruling 2D-45). It is that
  /// map as read: so a plugin v2 installed sees the install fields v2 gave it
  /// (`repositoryId`, `repositoryUrl`, `installSha256` and `installSha256At`),
  /// as v2's `ExtensionPlugin.manifest` held them. It gives null when
  /// `plugin.js` is missing, or when neither manifest exists.
  ///
  /// The manifest is read as v2's `ExtensionPlugin.fromJson` read the fields
  /// the runtime uses: a JSON object with a text `packageName`, a whole-number
  /// `version` (1 when absent), and `providers`, when present, a list whose
  /// objects have text fields. Text that is not UTF-8, a manifest v2 could not
  /// read, and a package name the player uses itself
  /// ([kPlayerProviderNames]), are refused with a [FormatException] that
  /// names the file and what is wrong, and quotes nothing of it. A broken
  /// `meta.json` is not passed over for `plugin.json`: v2 failed on it too. A
  /// file that cannot be read for another reason throws as `dart:io` does.
  static Future<SkyStreamPluginSource?> read(
    Directory pluginFolder, {
    String? customBaseUrl,
  }) async {
    final folder = pluginFolder.path;
    final decoded = await runExtensionWorker(
      () => _readFolder(folder),
      debugName: 'skystream-source',
    );
    if (decoded == null) return null;
    debugLastDecodedOn = decoded.decodedOn;
    return SkyStreamPluginSource(
      packageName: decoded.packageName,
      version: decoded.version,
      manifest: decoded.manifest,
      script: decoded.script,
      customBaseUrl: customBaseUrl,
      manifestKey: decoded.key ?? _uniqueKey(),
    );
  }

  /// Reads [rows], each an installed plugin's record and its details (the
  /// `meta.json` its install stored, Ruling 2H-2), as sources in their
  /// folders: the folder of each is its package name under [pluginRoot], read
  /// at its first load ([loadScript]), and its custom base URL is the row's.
  /// The details are decoded off the calling isolate (Review Focus 5), in one
  /// worker for them all.
  ///
  /// **The folder** is v2's read/delete rule's (`resolvePluginPathWithin`,
  /// Ruling 2H-37), and that rule alone: a package name that names no folder
  /// strictly inside [pluginRoot] is left out, and any other is read whatever
  /// it looks like, as v2 read it, so a plugin already on disk keeps working.
  ///
  /// Each row's details are read as [read] reads a manifest, so the source's
  /// version is the manifest's, and its key ([manifestKey]) is made on the
  /// same worker. A row whose details cannot be read so, or whose manifest
  /// names another package, is left out too. A row left out gets a warning
  /// to [log] that names the plugin by its label and quotes nothing of the
  /// details.
  static Future<List<SkyStreamPluginSource>> readAll(
    List<(ExtensionPluginRecord, String?)> rows, {
    required String pluginRoot,
    ExtensionLog? log,
  }) async {
    if (rows.isEmpty) return const [];
    final inputs = [
      for (final (record, details) in rows) (record.id.id, details),
    ];
    final decoded = await _decodeAway(inputs, pluginRoot);
    debugLastDecodedOn = decoded.decodedOn;
    final sources = <SkyStreamPluginSource>[];
    for (final (i, (record, _)) in rows.indexed) {
      final (:manifest, :version, :folder, :skipped, :key) = decoded.entries[i];
      if (manifest == null || folder == null) {
        _warn(log, 'SkyStream plugin ${record.id.label} $skipped; skipped');
        continue;
      }
      sources.add(
        SkyStreamPluginSource.inFolder(
          packageName: record.id.id,
          version: version,
          manifest: manifest,
          folder: Directory(folder),
          customBaseUrl: record.customBaseUrl,
          manifestKey: key ?? _uniqueKey(),
        ),
      );
    }
    return sources;
  }

  /// The name of the isolate the last [read], [readAll] or [loadScript]
  /// decoded on, for tests: `skystream-script` for a folder source's
  /// `plugin.js`.
  @visibleForTesting
  static String? debugLastDecodedOn;

  /// The plugin's package name, its id in the SkyStream system.
  final String packageName;

  /// The plugin's version, as its manifest gives it.
  final int version;

  /// The manifest, `meta.json` or `plugin.json`, as JSON decodes it.
  final Map<String, Object?> manifest;

  /// The manifest's key: a SHA-256 of its JSON as `jsonEncode` writes it,
  /// its keys in their order, so two sources of one key have one manifest
  /// (`SkyStreamRuntime.register`'s test of a source registered again).
  ///
  /// [read] and [readAll] make it where they decode the manifest, on their
  /// worker, so comparing two of their sources encodes nothing on the calling
  /// isolate (the final review's M1). A source given its manifest and no key
  /// makes it on the calling isolate when first asked
  /// ([debugManifestKeysMadeHere]). A manifest that will not encode has a key
  /// no other source has, so it always counts as changed.
  late final String manifestKey = _givenKey ?? _keyMadeHere();

  final String? _givenKey;

  String _keyMadeHere() {
    debugManifestKeysMadeHere++;
    return _manifestKeyOf(manifest) ?? _uniqueKey();
  }

  /// How many sources made their manifest's key on the calling isolate, for
  /// tests: a source [read] or [readAll] made never does.
  @visibleForTesting
  static int debugManifestKeysMadeHere = 0;

  /// The keys of manifests that would not encode, each one's own.
  static int _unencodable = 0;

  static String _uniqueKey() => 'unencodable ${_unencodable++}';

  /// `plugin.js`, for a source that holds it: null for one in its [folder].
  final String? script;

  /// The folder whose `plugin.js` is the code, for a source in its folder
  /// ([SkyStreamPluginSource.inFolder]): null for one that holds its
  /// [script].
  final Directory? folder;

  /// The person's own base URL for the plugin, or null.
  final String? customBaseUrl;

  /// The plugin's id: the package, as the runtime and its stores name it.
  ExtensionId get id => ExtensionId(ExtensionSystem.skystream, packageName);

  /// The plugin's code: [script], or the `plugin.js` of its [folder], read and
  /// decoded on a worker isolate, `skystream-script`, and kept by nobody here:
  /// each call reads the file again. A provider calls it once, on its first
  /// call, and keeps the wrapper it builds (Ruling 2H-2).
  ///
  /// A file that cannot be read fails as [ExtensionFailed], naming no path:
  /// `plugin.js is missing` when there is none, `plugin.js is not UTF-8 text`,
  /// or the error's type for anything else.
  Future<String> loadScript() async {
    final script = this.script;
    if (script != null) return script;
    final read = await _readScriptAway('${folder!.path}/plugin.js');
    debugLastDecodedOn = read.decodedOn;
    final code = read.script;
    if (code == null) throw ExtensionFailed(id, read.error!, isOurs: true);
    return code;
  }

  /// The sub-providers the manifest declares, parsed as v2's
  /// `ExtensionPlugin.fromJson` parsed them: entries that are no object, and
  /// those with no id, are left out. Null when the manifest has no list.
  ///
  /// So the plugin is one of three kinds (`ExtensionManager._loadPlugin`):
  /// - **null:** one provider, the plugin's own namespace;
  /// - **a list:** its sub-providers, each a namespace of its own;
  /// - **an empty list:** a dynamic plugin, whose sub-providers its
  ///   `getProviders()` gives (`SkyStreamRuntime.providersOf`).
  ///
  /// A list whose objects have fields of the wrong type throws a
  /// [FormatException]: v2 could not load such a plugin, and [read] refuses
  /// its manifest.
  List<SkyStreamSubProvider>? get declaredProviders {
    final raw = manifest['providers'];
    if (raw is! List) return null;
    return _declared(raw, 'the manifest');
  }

  /// [raw], a manifest's `providers`, as v2 read it, for the manifest named
  /// [name].
  static List<SkyStreamSubProvider> _declared(List<dynamic> raw, String name) {
    try {
      return parseSkyStreamSubProviders(raw);
    } on TypeError {
      throw FormatException('$name has a provider whose fields are not text');
    }
  }

  static void _warn(ExtensionLog? log, String line) {
    try {
      log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the read.
    }
  }

  @override
  String toString() => 'SkyStreamPluginSource($packageName, v$version)';
}

/// What [_readFolder] read, in the helper isolate, with the manifest's key
/// (null when it will not encode).
typedef _Decoded = ({
  String packageName,
  int version,
  Map<String, Object?> manifest,
  String? key,
  String script,
  String? decodedOn,
});

/// Reads and decodes the plugin in [folder], in the helper isolate. Null when
/// a file is missing.
Future<_Decoded?> _readFolder(String folder) async {
  final List<int> script;
  try {
    script = await File('$folder/plugin.js').readAsBytes();
  } on PathNotFoundException {
    return null;
  }
  // v2's listing order (`plugin_storage_service.dart:365-395`): the install's
  // meta.json when there is one, else the plugin's own plugin.json.
  final manifest =
      await _readManifest(folder, 'meta.json') ??
      await _readManifest(folder, 'plugin.json');
  if (manifest == null) return null;
  final (name, bytes) = manifest;
  final String code;
  final Object? json;
  try {
    code = utf8.decode(script);
  } on FormatException {
    throw const FormatException('plugin.js is not UTF-8 text');
  }
  try {
    json = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw FormatException('$name is not JSON in UTF-8');
  }
  final fields = _fieldsOf(json, name);
  return (
    packageName: fields.packageName,
    version: fields.version,
    manifest: fields.manifest,
    key: _manifestKeyOf(fields.manifest),
    script: code,
    decodedOn: Isolate.current.debugName,
  );
}

/// [manifest]'s key ([SkyStreamPluginSource.manifestKey]): a SHA-256 of its
/// JSON as `jsonEncode` writes it. Null when it will not encode, nested too
/// deep, say. It never throws.
String? _manifestKeyOf(Map<String, Object?> manifest) {
  try {
    return sha256.convert(utf8.encode(jsonEncode(manifest))).toString();
  } on Object {
    return null;
  }
}

/// Why a plugin called as the player calls its own sources is refused
/// ([kPlayerProviderNames]): its titles carry its package name as their
/// provider, and would be played as the person's own files and links. The
/// player goes by the exact name, so one that is spelled otherwise, `local`,
/// does no harm: it goes on working where it is installed, and only a new one
/// is refused, by its archive.
const String _reservedName = 'a name the app uses itself';

/// [json], the manifest [name], read as v2's `ExtensionPlugin.fromJson` read
/// the fields the runtime uses (see [SkyStreamPluginSource.read]), but for a
/// package name the player uses itself, which v2 took. It throws a
/// [FormatException] that names [name] and what is wrong, and quotes nothing.
({String packageName, int version, Map<String, Object?> manifest}) _fieldsOf(
  Object? json,
  String name,
) {
  if (json is! Map<String, Object?>) {
    throw FormatException('$name is not a JSON object');
  }
  final packageName = json['packageName'];
  if (packageName is! String) {
    throw FormatException('$name has no packageName text');
  }
  if (kPlayerProviderNames.contains(packageName)) {
    throw FormatException('$name has $_reservedName');
  }
  final version = json['version'] ?? 1;
  if (version is! int) {
    throw FormatException('$name has a version that is no integer');
  }
  final providers = json['providers'];
  if (providers != null && providers is! List) {
    throw FormatException('$name has providers that are no list');
  }
  if (providers is List) SkyStreamPluginSource._declared(providers, name);
  return (packageName: packageName, version: version, manifest: json);
}

/// The bytes of the manifest [name] in [folder], with its name, or null when
/// it is missing.
Future<(String, List<int>)?> _readManifest(String folder, String name) async {
  try {
    return (name, await File('$folder/$name').readAsBytes());
  } on PathNotFoundException {
    return null;
  }
}

/// What [_readScript] read: the code, or why there is none, and the isolate
/// it ran on. It crosses back by `Isolate.exit`, so the code is not copied.
typedef _Script = ({String? script, String? error, String? decodedOn});

/// Reads the `plugin.js` at [path] in a worker. A top-level function, so that
/// the closure it sends captures [path] alone.
Future<_Script> _readScriptAway(String path) =>
    runExtensionWorker(() => _readScript(path), debugName: _scriptIsolate);

/// The code in the file at [path], or why it cannot be had, naming no path.
/// It never throws.
_Script _readScript(String path) {
  final decodedOn = Isolate.current.debugName;
  String? error;
  try {
    final bytes = File(path).readAsBytesSync();
    return (script: utf8.decode(bytes), error: null, decodedOn: decodedOn);
  } on PathNotFoundException {
    error = 'plugin.js is missing';
  } on FormatException {
    error = 'plugin.js is not UTF-8 text';
  } on Object catch (cause) {
    error = 'plugin.js could not be read (${cause.runtimeType})';
  }
  return (script: null, error: error, decodedOn: decodedOn);
}

/// What [_decodeOne] made of one row: its manifest, its version, its folder
/// and its manifest's key (null when it will not encode), or, with no
/// manifest, why the row is left out.
typedef _Entry = ({
  Map<String, Object?>? manifest,
  int version,
  String? folder,
  String? skipped,
  String? key,
});

/// Decodes [inputs], each a package name and its details, in a worker, for
/// folders under [root]. A top-level function, so that the closure it sends
/// captures [inputs] and [root] alone.
Future<({List<_Entry> entries, String? decodedOn})> _decodeAway(
  List<(String, String?)> inputs,
  String root,
) => runExtensionWorker(
  () => _decodeAll(inputs, root),
  debugName: _sourcesIsolate,
);

({List<_Entry> entries, String? decodedOn}) _decodeAll(
  List<(String, String?)> inputs,
  String root,
) => (
  entries: [
    for (final (name, details) in inputs) _decodeOne(root, name, details),
  ],
  decodedOn: Isolate.current.debugName,
);

/// The package [packageName]'s folder under [root], by the read/delete rule
/// ([resolvePluginPathWithin]), and [details] read as its manifest. It never
/// throws.
_Entry _decodeOne(String root, String packageName, String? details) {
  final folder = resolvePluginPathWithin(root, packageName);
  if (folder == null) {
    return (
      manifest: null,
      version: 0,
      folder: null,
      skipped: 'names no folder inside the plugin root',
      key: null,
    );
  }
  if (kPlayerProviderNames.contains(packageName)) {
    return (
      manifest: null,
      version: 0,
      folder: null,
      skipped: 'has $_reservedName',
      key: null,
    );
  }
  const unreadable = (
    manifest: null,
    version: 0,
    folder: null,
    skipped: 'has no readable details',
    key: null,
  );
  if (details == null) return unreadable;
  try {
    final fields = _fieldsOf(jsonDecode(details), 'its details');
    if (fields.packageName != packageName) {
      return (
        manifest: null,
        version: 0,
        folder: null,
        skipped: 'has the details of another package',
        key: null,
      );
    }
    return (
      manifest: fields.manifest,
      version: fields.version,
      folder: folder,
      skipped: null,
      key: _manifestKeyOf(fields.manifest),
    );
  } on Object {
    return unreadable;
  }
}
