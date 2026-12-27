/// The compatibility set's pins (plan 2K, Ruling 2K-5): what
/// `tool/compat/pins.yaml` records of spec §11's set, read and written.
///
/// The file holds no address. It names repositories (`owner/repo`), refs,
/// paths, versions, sizes and hashes, and `tool/compat/fetch.dart` builds
/// every address from them.
library;

import 'dart:convert';

import 'package:yaml/yaml.dart';

/// One pinned CloudStream plugin: its listing entry as it read when it was
/// pinned. Its version is the pin; its size and hash say which build of that
/// version was pinned.
final class CloudStreamPin {
  const CloudStreamPin({
    required this.internalName,
    required this.version,
    required this.fileSize,
    required this.sha256,
  });

  /// The listing's `internalName`. The fetched file is `<internalName>.cs3`.
  final String internalName;

  /// The listing's `version`. A listing at another version has moved on.
  final int version;

  /// The `.cs3` file's size in bytes.
  final int fileSize;

  /// The `.cs3` file's SHA-256 in lower-case hex: the listing's `fileHash`
  /// without its `sha256-`.
  final String sha256;

  @override
  bool operator ==(Object other) =>
      other is CloudStreamPin &&
      other.internalName == internalName &&
      other.version == version &&
      other.fileSize == fileSize &&
      other.sha256 == sha256;

  @override
  int get hashCode => Object.hash(internalName, version, fileSize, sha256);

  @override
  String toString() =>
      'CloudStreamPin($internalName, version $version, $fileSize bytes, '
      'sha256 $sha256)';
}

/// The pins file: CloudStream's pinned plugins and the listing they come
/// from, and the Nuvio template's commit, path, size and blob.
final class CompatPins {
  const CompatPins({
    required this.cloudStreamRepository,
    required this.listingRef,
    required this.listingPath,
    required this.buildsCommit,
    required this.masterCommit,
    required this.plugins,
    required this.nuvioRepository,
    required this.nuvioCommit,
    required this.nuvioPath,
    required this.nuvioSize,
    required this.nuvioBlob,
  });

  /// Reads the pins from [yaml]. It throws a [FormatException] that names the
  /// field for anything a fetch could not use: a field that is missing, or
  /// mistyped (a commit that is not 40 hexadecimal digits, a version that is
  /// not a whole number, a repository that is not `owner/repo`), a field it
  /// does not know, or a plugin named twice.
  static CompatPins parse(String yaml) {
    final Object? doc;
    try {
      doc = loadYaml(yaml);
    } on YamlException catch (e) {
      throw FormatException('The pins are not YAML: ${e.message}');
    }
    final top = _fields(doc, 'the pins', const ['cloudstream', 'nuvio']);
    const cs = 'cloudstream';
    final cloudStream = _fields(top[cs], cs, const [
      'repository',
      'listing',
      'builds',
      'master',
      'plugins',
    ]);
    final listing = _fields(cloudStream['listing'], '$cs.listing', const [
      'ref',
      'path',
    ]);
    final pluginsNode = cloudStream['plugins'];
    if (pluginsNode is! List || pluginsNode.isEmpty) {
      throw FormatException(
        pluginsNode == null
            ? '$cs.plugins is missing.'
            : '$cs.plugins must be a list of plugins, at least one.',
      );
    }
    final plugins = <CloudStreamPin>[];
    for (final (i, node) in pluginsNode.indexed) {
      final where = '$cs.plugins[$i]';
      final plugin = _fields(node, where, const [
        'internalName',
        'version',
        'fileSize',
        'sha256',
      ]);
      final pin = CloudStreamPin(
        internalName: _text(plugin, where, 'internalName', _fileStem),
        version: _whole(plugin, where, 'version'),
        fileSize: _whole(plugin, where, 'fileSize'),
        sha256: _text(plugin, where, 'sha256', _sha256),
      );
      if (plugins.any((p) => p.internalName == pin.internalName)) {
        throw FormatException(
          '$where.internalName: ${pin.internalName} is pinned twice.',
        );
      }
      plugins.add(pin);
    }
    const nu = 'nuvio';
    final nuvio = _fields(top[nu], nu, const [
      'repository',
      'commit',
      'path',
      'size',
      'blob',
    ]);
    return CompatPins(
      cloudStreamRepository: _text(cloudStream, cs, 'repository', _repository),
      listingRef: _text(listing, '$cs.listing', 'ref', _ref),
      listingPath: _text(listing, '$cs.listing', 'path', _path),
      buildsCommit: _text(cloudStream, cs, 'builds', _commit),
      masterCommit: _text(cloudStream, cs, 'master', _commit),
      plugins: List.unmodifiable(plugins),
      nuvioRepository: _text(nuvio, nu, 'repository', _repository),
      nuvioCommit: _text(nuvio, nu, 'commit', _commit),
      nuvioPath: _text(nuvio, nu, 'path', _path),
      nuvioSize: _whole(nuvio, nu, 'size'),
      nuvioBlob: _text(nuvio, nu, 'blob', _commit),
    );
  }

  /// The repository the listing and the plugins come from: `owner/repo`.
  final String cloudStreamRepository;

  /// The ref the listing is read at, live: the `builds` branch.
  final String listingRef;

  /// The listing's path in the repository: `plugins.json`.
  final String listingPath;

  /// The `builds` commit the pins were read from. Provenance only: the branch
  /// is one commit, force-pushed at every build, so the commit itself may be
  /// gone (R§6.1).
  final String buildsCommit;

  /// The source commit that build was made from, on `master`.
  final String masterCommit;

  /// The pinned plugins, in the file's order.
  final List<CloudStreamPin> plugins;

  /// The Nuvio template's repository: `owner/repo`.
  final String nuvioRepository;

  /// The commit the template is fetched at: never a branch, so its bytes
  /// cannot change.
  final String nuvioCommit;

  /// The template's path in the repository. The fetched file is named by its
  /// last segment.
  final String nuvioPath;

  /// The template's size in bytes.
  final int nuvioSize;

  /// The template's git blob SHA-1, in lower-case hex.
  final String nuvioBlob;

  /// The pins as `tool/compat/pins.yaml` holds them: a file [parse] reads
  /// back as these pins. A value that YAML would read as anything but itself
  /// is quoted.
  String toYaml() {
    final out = StringBuffer()
      ..writeln(
        "# tool/compat/pins.yaml: spec §11's compatibility set, pinned (plan "
        '2K, Ruling',
      )
      ..writeln(
        '# 2K-5). No address: tool/compat/fetch.dart builds each one. Review a',
      )
      ..writeln('# change from `fetch.dart pin` before committing it.')
      ..writeln('cloudstream:')
      ..writeln('  repository: ${_scalar(cloudStreamRepository)}')
      ..writeln(
        '  listing: {ref: ${_scalar(listingRef)}, '
        'path: ${_scalar(listingPath)}}',
      )
      ..writeln(
        '  builds: ${_scalar(buildsCommit)}   # provenance only: force-pushed',
      )
      ..writeln('  master: ${_scalar(masterCommit)}')
      ..writeln('  plugins:');
    for (final pin in plugins) {
      out.writeln(
        '    - {internalName: ${_scalar(pin.internalName)}, '
        'version: ${pin.version}, fileSize: ${pin.fileSize}, '
        'sha256: ${_scalar(pin.sha256)}}',
      );
    }
    out
      ..writeln('nuvio:')
      ..writeln('  repository: ${_scalar(nuvioRepository)}')
      ..writeln('  commit: ${_scalar(nuvioCommit)}')
      ..writeln('  path: ${_scalar(nuvioPath)}')
      ..writeln('  size: $nuvioSize')
      ..writeln('  blob: ${_scalar(nuvioBlob)}');
    return '$out';
  }
}

/// A field's expected shape, and its name in a complaint.
typedef _Shape = ({RegExp pattern, String name});

/// `owner/repo`: a name, never an address.
final _Shape _repository = (
  pattern: RegExp(r'^(?!.*\.\.)[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'),
  name: 'a repository, owner/repo',
);

/// A branch or tag, or a commit.
final _Shape _ref = (
  pattern: RegExp(r'^(?!.*\.\.)[A-Za-z0-9_][A-Za-z0-9_./-]*$'),
  name: 'a ref',
);

/// A path inside a repository: relative, with no `..`.
final _Shape _path = (
  pattern: RegExp(r'^(?!.*\.\.)[A-Za-z0-9_][A-Za-z0-9_./-]*$'),
  name: 'a path in the repository',
);

/// A name a file can be called by: no folder, no `..`.
final _Shape _fileStem = (
  pattern: RegExp(r'^(?!.*\.\.)[A-Za-z0-9_][A-Za-z0-9_.-]*$'),
  name: 'a plugin name',
);

/// A git commit or blob.
final _Shape _commit = (
  pattern: RegExp(r'^[0-9a-f]{40}$'),
  name: '40 lower-case hexadecimal digits',
);

/// A SHA-256.
final _Shape _sha256 = (
  pattern: RegExp(r'^[0-9a-f]{64}$'),
  name: '64 lower-case hexadecimal digits',
);

/// [node] as a map of [names] alone, [where] naming it in a complaint.
Map<Object?, Object?> _fields(Object? node, String where, List<String> names) {
  if (node == null) throw FormatException('$where is missing.');
  if (node is! Map) {
    throw FormatException('$where must be a map of ${names.join(', ')}.');
  }
  for (final key in node.keys) {
    if (!names.contains(key)) {
      throw FormatException('$where has a field it does not know: $key.');
    }
  }
  return node;
}

/// [node]'s text field [name], of [shape].
String _text(
  Map<Object?, Object?> node,
  String where,
  String name,
  _Shape shape,
) {
  final value = node[name];
  if (value == null) throw FormatException('$where.$name is missing.');
  if (value is! String || !shape.pattern.hasMatch(value)) {
    throw FormatException('$where.$name must be ${shape.name}, not $value.');
  }
  return value;
}

/// [node]'s field [name], a whole number of zero or more.
int _whole(Map<Object?, Object?> node, String where, String name) {
  final value = node[name];
  if (value == null) throw FormatException('$where.$name is missing.');
  if (value is! int || value < 0) {
    throw FormatException(
      '$where.$name must be a whole number of zero or more, not $value.',
    );
  }
  return value;
}

/// [value] as YAML writes it in a flow map: plain when it reads back as
/// itself, or quoted, as `"123"` and `"true"` must be.
String _scalar(String value) {
  try {
    final read = loadYaml('{v: $value}');
    if (read is Map && read['v'] == value) return value;
  } on YamlException {
    // Quoted below.
  }
  return jsonEncode(value);
}
