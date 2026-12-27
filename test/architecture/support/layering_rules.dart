import 'dart:io';

import 'package:yaml/yaml.dart';

import '../../../tool/src/workspace.dart';
import 'dart_sources.dart';

/// One breach of a rule, printed as `rule path:line  detail`.
///
/// The architecture guards share this type, so a failing test prints a line an
/// editor can open.
class Violation {
  const Violation({
    required this.rule,
    required this.path,
    required this.line,
    required this.detail,
  });

  /// The rule id, such as `legacy-import`.
  final String rule;

  /// The repo path of the file that breaks the rule.
  final String path;

  /// The 1-based line, or 0 for a rule that reads a file without a line to point
  /// at, such as a pubspec's list of dependencies.
  final int line;

  /// What is wrong, and what to do about it where the rule has an answer.
  final String detail;

  @override
  String toString() => '$rule $path${line > 0 ? ':$line' : ''}  $detail';
}

/// The local packages each workspace member may list under `dependencies`
/// (spec §5.1): the direction of the package graph.
///
/// A local package that is in no row is allowed to nobody. That covers
/// `skystream` and `flutter_torrent_server`, which no member uses, and
/// `sky_test`, which a member lists under `dev_dependencies` only.
const Map<String, Set<String>> kAllowedLocalDeps = {
  'nightfall': {},
  'sky_core': {},
  'sky_net': {'sky_core', 'challenge_browser'},
  'sky_data': {'sky_core', 'sky_net'},
  'sky_extensions': {
    'sky_core',
    'sky_net',
    'sky_data',
    'flutter_js_ng',
    'cs3_engine',
    'challenge_browser',
  },
  'sky_downloads': {'sky_core', 'sky_net'},
  // The player's port names no other package of ours, and each engine only the
  // port.
  'sky_player_platform_interface': {},
  'sky_player_android': {'sky_player_platform_interface'},
  'sky_player_darwin': {'sky_player_platform_interface'},
  'sky_player_mpv': {'sky_player_platform_interface'},
  'sky_test': {
    'nightfall',
    'sky_core',
    'sky_net',
    'sky_data',
    'sky_extensions',
  },
};

/// What the dependency rules read from one `pubspec.yaml`.
class PackageSpec {
  const PackageSpec({
    required this.name,
    required this.flutterSdk,
    required this.deps,
    required this.devDeps,
  });

  final String name;

  /// Whether the package depends on the Flutter SDK: a `sdk: flutter` entry
  /// under `dependencies` or `dev_dependencies`, or a `flutter:` constraint
  /// under `environment`.
  final bool flutterSdk;

  /// The names under `dependencies`.
  final Set<String> deps;

  /// The names under `dev_dependencies`.
  final Set<String> devDeps;
}

/// Reads the pubspec at the repo-relative [pubspecPath]. Run this from the
/// repository root, as `flutter test` does.
PackageSpec readPackageSpec(String pubspecPath) {
  final pubspec = loadYaml(File(pubspecPath).readAsStringSync()) as YamlMap;
  final dependencies = pubspec['dependencies'] as YamlMap?;
  final devDependencies = pubspec['dev_dependencies'] as YamlMap?;
  final environment = pubspec['environment'] as YamlMap?;
  bool fromFlutterSdk(YamlMap? section) =>
      section != null &&
      section.values.any((it) => it is YamlMap && it['sdk'] == 'flutter');
  return PackageSpec(
    name: pubspec['name'] as String,
    flutterSdk:
        fromFlutterSdk(dependencies) ||
        fromFlutterSdk(devDependencies) ||
        (environment?.containsKey('flutter') ?? false),
    deps: {...?dependencies?.keys.cast<String>()},
    devDeps: {...?devDependencies?.keys.cast<String>()},
  );
}

/// The v2 files that new code may still import, because nothing new does their
/// work yet. The list only shrinks: a file leaves it with its last importer, or
/// when it is rewritten and leaves `legacy_paths.txt`.
const Set<String> kImportableLegacy = {
  'lib/core/services/local_proxy_service.dart',
  'lib/features/settings/presentation/player_settings_provider.dart',
};

/// The importers the layering rules read: the files under the app's `lib/` and
/// under each member's `lib/`.
final _libFile = RegExp(r'^(lib|packages/[^/]+/lib)/');

/// The player's public file.
const _playerBarrel = 'lib/features/player/player.dart';

final _featureFolder = RegExp(r'^lib/features/([^/]+)/');

/// `a` for a path under `lib/features/a/`, or `null` for any other path.
String? _featureOf(String path) => _featureFolder.firstMatch(path)?.group(1);

/// [d] in words, for a violation's detail: `imports lib/core/x.dart`.
String _describe(Directive d) =>
    '${d.isExport ? 'exports' : 'imports'} ${d.target}';

Violation _at(Directive d, String rule, String detail) =>
    Violation(rule: rule, path: d.from, line: d.line, detail: detail);

/// The `feature-barrel`, `app-import`, `legacy-import`, `common-direction` and
/// `player-import` violations in [files], in file order.
///
/// Only the files under `lib/` and `packages/*/lib/` are importers. [legacy]
/// holds the v2 paths. The three rules about new code, `feature-barrel`,
/// `legacy-import` and `player-import`, skip the importers in it, and
/// `legacy-import` lets a legacy target through when it is in
/// [importableLegacy]. Only `lib/app/`, the composition root, may import the
/// player, and only through its public file: an import of `lib/features/player/`
/// from outside it is left to `player-import` alone, so `feature-barrel` and
/// `common-direction` never report it as well. What the player itself imports is
/// held as in every feature.
List<Violation> layeringViolations(
  List<SourceFile> files, {
  required Set<String> legacy,
  required Set<String> importableLegacy,
}) {
  final found = <Violation>[];
  for (final file in files) {
    if (!_libFile.hasMatch(file.path)) continue;
    final isNewCode = !legacy.contains(file.path);
    final feature = _featureOf(file.path);
    for (final d in directivesOf(file)) {
      final target = d.target;
      if (target == null) continue;
      final targetFeature = _featureOf(target);
      final isPlayer = targetFeature == 'player';
      if (isNewCode &&
          feature != null &&
          targetFeature != null &&
          targetFeature != feature &&
          !isPlayer &&
          target != 'lib/features/$targetFeature/$targetFeature.dart') {
        found.add(
          _at(
            d,
            'feature-barrel',
            '${_describe(d)}; reach lib/features/$targetFeature/ through '
                'lib/features/$targetFeature/$targetFeature.dart',
          ),
        );
      }
      if (target.startsWith('lib/app/') &&
          file.path != 'lib/main.dart' &&
          !file.path.startsWith('lib/app/')) {
        found.add(
          _at(
            d,
            'app-import',
            '${_describe(d)}; only lib/main.dart and lib/app/ import lib/app/',
          ),
        );
      }
      if (isNewCode &&
          legacy.contains(target) &&
          !importableLegacy.contains(target)) {
        found.add(
          _at(
            d,
            'legacy-import',
            '${_describe(d)}, a v2 file; new code may import only those in '
                'kImportableLegacy',
          ),
        );
      }
      if (file.path.startsWith('lib/common/') &&
          ((target.startsWith('lib/features/') && !isPlayer) ||
              target.startsWith('lib/app/'))) {
        found.add(
          _at(
            d,
            'common-direction',
            '${_describe(d)}; lib/common/ may import neither lib/features/ nor '
                'lib/app/',
          ),
        );
      }
      if (isNewCode &&
          isPlayer &&
          feature != 'player' &&
          !(file.path.startsWith('lib/app/') && target == _playerBarrel)) {
        found.add(
          _at(
            d,
            'player-import',
            '${_describe(d)}; only lib/app/ imports the player, through '
                '$_playerBarrel',
          ),
        );
      }
    }
  }
  return found;
}

/// Every package a pubspec can name as local: the members, the player's engines,
/// the kept packages and the app.
final _localPackages = {
  ...kWorkspacePackages,
  ...kPlayerEnginePackages,
  ...kKeptPackages,
  'skystream',
};

/// The members that stay pure Dart: no Flutter SDK, no `dart:ui`.
const _pureDartMembers = {'sky_core', 'sky_downloads'};

final _memberLibFile = RegExp(r'^packages/([^/]+)/lib/');

/// The `package-deps` and `package-imports` violations of the members in
/// [specs], keyed by member name, with [packageLibFiles] their library files.
///
/// `package-deps` reads each spec: a local dependency outside the member's
/// [kAllowedLocalDeps] row, and a pure Dart member on the Flutter SDK.
/// `sky_test` under `dependencies` is also reported by
/// [sharedTestPackageViolations]. `package-imports` reads each file: a
/// `package:` import of a package that is neither the member nor one of its
/// `dependencies`, and a pure Dart member importing `package:flutter` or
/// `dart:ui`. A file whose member is not in [specs] is skipped.
List<Violation> packageViolations(
  Map<String, PackageSpec> specs,
  List<SourceFile> packageLibFiles,
) {
  final found = <Violation>[];
  for (final MapEntry(key: member, value: spec) in specs.entries) {
    final pubspec = 'packages/$member/pubspec.yaml';
    final allowed = kAllowedLocalDeps[member] ?? const <String>{};
    for (final dep in spec.deps) {
      if (!_localPackages.contains(dep) || allowed.contains(dep)) continue;
      found.add(
        Violation(
          rule: 'package-deps',
          path: pubspec,
          line: 0,
          detail:
              '$member may not depend on $dep (it may depend on '
              '${allowed.isEmpty ? 'no local package' : allowed.join(', ')})',
        ),
      );
    }
    if (_pureDartMembers.contains(member) && spec.flutterSdk) {
      found.add(
        Violation(
          rule: 'package-deps',
          path: pubspec,
          line: 0,
          detail: '$member depends on the Flutter SDK; it is pure Dart',
        ),
      );
    }
  }
  for (final file in packageLibFiles) {
    final member = _memberLibFile.firstMatch(file.path)?[1];
    final spec = specs[member];
    if (member == null || spec == null) continue;
    for (final d in directivesOf(file)) {
      final package = d.uri.startsWith('package:')
          ? d.uri.substring('package:'.length).split('/').first
          : null;
      final verb = d.isExport ? 'exports' : 'imports';
      if (package != null &&
          package != member &&
          !spec.deps.contains(package)) {
        found.add(
          Violation(
            rule: 'package-imports',
            path: file.path,
            line: d.line,
            detail:
                '$verb package:$package, which $member does not list under '
                'dependencies',
          ),
        );
      } else if (_pureDartMembers.contains(member) &&
          (package == 'flutter' || d.uri == 'dart:ui')) {
        found.add(
          Violation(
            rule: 'package-imports',
            path: file.path,
            line: d.line,
            detail: '$verb ${d.uri}; $member is pure Dart',
          ),
        );
      }
    }
  }
  return found;
}

/// The `sky_test` part of `package-deps`: test support is listed only under
/// `dev_dependencies`, in [root] and in every member of [specs].
List<Violation> sharedTestPackageViolations(
  PackageSpec root,
  Map<String, PackageSpec> specs,
) {
  final pubspecs = {
    'pubspec.yaml': root,
    for (final MapEntry(key: member, value: spec) in specs.entries)
      'packages/$member/pubspec.yaml': spec,
  };
  return [
    for (final MapEntry(key: path, value: spec) in pubspecs.entries)
      if (spec.deps.contains('sky_test'))
        Violation(
          rule: 'package-deps',
          path: path,
          line: 0,
          detail:
              '${spec.name} lists sky_test under dependencies; test support '
              'belongs under dev_dependencies',
        ),
  ];
}
