import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart';

List<SourceFile> _files(Map<String, String> m) => [
  for (final e in m.entries) parseSource(e.key, e.value),
];
List<String> _rules(List<Violation> v) => v.map((x) => x.rule).toList();

/// The members that hold no Flutter.
const _pureDart = {'sky_core', 'sky_downloads'};

void main() {
  const importable = {'lib/core/storage/history_repository.dart'};
  const legacy = {
    'lib/features/search/presentation/search_screen.dart',
    'lib/core/storage/history_repository.dart',
    'lib/core/storage/storage_service.dart',
  };
  List<Violation> check(Map<String, String> m) => layeringViolations(
    _files(m),
    legacy: legacy,
    importableLegacy: importable,
  );

  test('a feature reaches another feature only through its public file', () {
    expect(
      _rules(
        check({
          'lib/features/home/presentation/home_tab.dart': "import 'package:skystream/features/library/application/library_controller.dart';",
        }),
      ),
      ['feature-barrel'],
    );
    expect(
      check({
        'lib/features/home/presentation/home_tab.dart':
            "import 'package:skystream/features/library/library.dart';",
      }),
      isEmpty,
    );
  });
  // Only lib/app, the composition root, may import the player, so this import
  // is reported once, by player-import.
  test(
    'the player import is reported once, by player-import and not by feature-barrel',
    () => expect(
      _rules(
        check({
          'lib/features/developer/rows/developer_rows.dart':
              "import 'package:skystream/features/player/domain/qoe_log.dart';",
        }),
      ),
      ['player-import'],
    ),
  );
  test('only lib/main.dart imports lib/app', () {
    expect(
      _rules(
        check({
          'lib/common/x.dart': "import 'package:skystream/app/app.dart';",
        }),
      ),
      containsAll(['app-import']),
    );
    expect(
      check({
        'lib/main.dart':
            "import 'package:skystream/app/bootstrap/bootstrap.dart';",
      }),
      isEmpty,
    );
  });
  test('new code imports no legacy path except those it still needs', () {
    expect(
      _rules(
        check({
          'lib/app/router/x.dart':
              "import 'package:skystream/core/storage/storage_service.dart';",
        }),
      ),
      ['legacy-import'],
    );
    expect(
      check({
        'lib/app/router/x.dart':
            "import 'package:skystream/core/storage/history_repository.dart';",
      }),
      isEmpty,
    );
  });
  test(
    'legacy files may import legacy files',
    () => expect(
      check({
        'lib/core/storage/history_repository.dart':
            "import 'storage_service.dart';",
      }),
      isEmpty,
    ),
  );
  test(
    'lib/common imports neither features nor app',
    () => expect(
      _rules(
        check({
          'lib/common/net/x.dart':
              "import 'package:skystream/features/home/home.dart';",
        }),
      ),
      ['common-direction'],
    ),
  );
  test('packages follow the spec 5.1 direction', () {
    final specs = {
      'sky_core': const PackageSpec(
        name: 'sky_core',
        flutterSdk: true,
        deps: {},
        devDeps: {},
      ),
      'sky_net': const PackageSpec(
        name: 'sky_net',
        flutterSdk: true,
        deps: {'sky_core', 'sky_data'},
        devDeps: {},
      ),
    };
    final v = packageViolations(
      specs,
      _files({
        'packages/sky_net/lib/src/a.dart':
            "import 'package:nightfall/nightfall.dart';",
      }),
    );
    expect(
      _rules(v),
      unorderedEquals(['package-deps', 'package-deps', 'package-imports']),
    );
  });

  test('the tree follows every layering rule', () {
    final scope = CodeScope(Directory.current);
    final libFiles = scope.dartFiles().where((f) => f.startsWith('lib/'));
    final v = layeringViolations(
      loadSources(libFiles),
      legacy: scope.legacyPaths,
      importableLegacy: kImportableLegacy,
    );
    expect(v, isEmpty, reason: v.join('\n'));
  });
  test('the v2 files that new code may import are v2 files that it does '
      'import: the list only shrinks', () {
    final scope = CodeScope(Directory.current);
    final imported = {
      for (final file in loadSources(scope.newAppCodeFiles()))
        for (final d in directivesOf(file)) ?d.target,
    };
    expect(kImportableLegacy.difference(scope.legacyPaths), isEmpty);
    expect(kImportableLegacy.difference(imported), isEmpty);
    // A line that comes together with its import would pass the two above.
    expect(kImportableLegacy.length, lessThanOrEqualTo(22));
  });
  test('the workspace follows the dependency direction', () {
    final specs = {
      for (final p in [...kWorkspacePackages, ...kPlayerEnginePackages])
        p: readPackageSpec('packages/$p/pubspec.yaml'),
    };
    final scope = CodeScope(Directory.current);
    final files = loadSources(
      scope
          .dartFiles()
          .followedBy(scope.engineFiles())
          .where((f) => RegExp(r'^packages/[^/]+/lib/').hasMatch(f)),
    );
    final v = [
      ...packageViolations(specs, files),
      ...sharedTestPackageViolations(readPackageSpec('pubspec.yaml'), specs),
    ];
    expect(v, isEmpty, reason: v.join('\n'));
  });

  // Beyond the nine above. Each test pins a clause of a rule, or one of the
  // readers, that those nine leave unchecked: delete the clause and one of
  // these fails.
  group('layeringViolations, further', () {
    const home = 'lib/features/home/presentation/home_tab.dart';
    const library = 'package:skystream/features/library';

    test('the barrel rule reads relative, exported and conditional URIs', () {
      for (final source in [
        "import '../../library/application/library_controller.dart';",
        "export '$library/application/library_controller.dart';",
        "import 'a.dart' if (dart.library.io) "
            "'$library/application/library_controller.dart';",
        // A nested file that shares the feature's name is not its public file.
        "import '$library/presentation/library.dart';",
      ]) {
        expect(_rules(check({home: source})), [
          'feature-barrel',
        ], reason: source);
      }
      for (final source in [
        "import '../../library/library.dart';",
        "import 'package:skystream/features/home/application/home_state.dart';",
      ]) {
        expect(check({home: source}), isEmpty, reason: source);
      }
    });

    test('the barrel rule binds new code in a feature, and only that', () {
      const internals =
          "import '$library/application/library_controller.dart';";
      // A v2 file, and a file outside the features.
      expect(
        check({
          'lib/features/search/presentation/search_screen.dart': internals,
        }),
        isEmpty,
      );
      expect(check({'lib/app/router/routes.dart': internals}), isEmpty);
    });

    test('app-import binds every importer but lib/main.dart and lib/app', () {
      const app = "import 'package:skystream/app/app.dart';";
      for (final importer in [
        'lib/core/storage/history_repository.dart', // a v2 file
        home,
        'packages/sky_net/lib/src/a.dart',
      ]) {
        expect(_rules(check({importer: app})), [
          'app-import',
        ], reason: importer);
      }
      expect(
        _rules(check({'lib/shared/x.dart': "import '../app/app.dart';"})),
        ['app-import'],
      );
      expect(check({'lib/app/router/x.dart': app}), isEmpty);
      // `lib/application/` is not `lib/app/`.
      expect(
        check({
          'lib/shared/x.dart': "import 'package:skystream/application/y.dart';",
        }),
        isEmpty,
      );
    });

    test(
      'legacy-import reads relative URIs and exports, in lib files only',
      () {
        const v2 =
            "import 'package:skystream/core/storage/storage_service.dart';";
        for (final source in [
          "import '../../core/storage/storage_service.dart';",
          "export 'package:skystream/core/storage/storage_service.dart';",
        ]) {
          expect(_rules(check({'lib/app/router/x.dart': source})), [
            'legacy-import',
          ], reason: source);
        }
        expect(_rules(check({'packages/sky_net/lib/src/a.dart': v2})), [
          'legacy-import',
        ]);
        expect(
          check({'test/app/x_test.dart': v2}),
          isEmpty,
        ); // a test is no importer
      },
    );

    test('lib/common reaches core, shared and itself, not features or app', () {
      expect(
        _rules(
          check({
            'lib/common/net/x.dart': "import 'package:skystream/app/app.dart';",
          }),
        ),
        unorderedEquals(['app-import', 'common-direction']),
      );
      expect(
        _rules(
          check({
            'lib/common/net/x.dart': "import '../../features/home/home.dart';",
          }),
        ),
        ['common-direction'],
      );
      expect(
        check({
          'lib/common/net/x.dart':
              "import 'package:skystream/shared/y.dart';\n"
              "import 'package:skystream/core/z.dart';\n"
              "import '../other.dart';",
          home: "import 'package:skystream/common/net/x.dart';",
          // `lib/commons/` is not `lib/common/`.
          'lib/commons/x.dart':
              "import 'package:skystream/features/home/home.dart';",
        }),
        isEmpty,
      );
    });

    test('a violation names its rule, file and URI line', () {
      final v = check({
        'lib/app/router/x.dart': "\n// v2\nimport 'package:skystream/core/storage/storage_service.dart';",
      }).single;
      expect(
        [v.rule, v.path, v.line],
        ['legacy-import', 'lib/app/router/x.dart', 3],
      );
      expect(
        v.toString(),
        startsWith('legacy-import lib/app/router/x.dart:3  '),
      );
    });

    // Only lib/app, the composition root, may import the player.
    test('player-import binds new code outside lib/app and the player', () {
      const player =
          "import 'package:skystream/features/player/domain/qoe_log.dart';";
      // A feature, lib/common, shared code, lib/main.dart and a package. The
      // finding is the player's alone: not also feature-barrel or
      // common-direction.
      for (final importer in [
        home,
        'lib/common/x.dart',
        'lib/shared/x.dart',
        'lib/main.dart',
        'packages/sky_net/lib/src/a.dart',
      ]) {
        expect(_rules(check({importer: player})), [
          'player-import',
        ], reason: importer);
      }
      // The composition root may, wherever in lib/app it sits, but only what
      // the player's public file offers, which nobody else may import either.
      const barrel = "import 'package:skystream/features/player/player.dart';";
      for (final importer in [
        'lib/app/router/x.dart',
        'lib/app/shell/desktop_title_bar.dart',
        'lib/app/bootstrap/bootstrap.dart',
      ]) {
        expect(check({importer: barrel}), isEmpty, reason: importer);
        expect(_rules(check({importer: player})), [
          'player-import',
        ], reason: importer);
      }
      expect(_rules(check({home: barrel})), ['player-import']);
      // The player's own files import each other as they like, and other
      // features as any feature does.
      const own = 'lib/features/player/presentation/x.dart';
      expect(check({own: player}), isEmpty);
      expect(
        _rules(
          check({
            own: "import '$library/application/library_controller.dart';",
          }),
        ),
        ['feature-barrel'],
      );
      // A v2 file may, in a feature or not.
      expect(
        check({'lib/features/search/presentation/search_screen.dart': player}),
        isEmpty,
      );
      expect(
        check({'lib/core/storage/history_repository.dart': player}),
        isEmpty,
      );
    });

    test('player-import reads relative, exported and conditional URIs', () {
      for (final source in [
        "import '../../player/domain/qoe_log.dart';",
        "export 'package:skystream/features/player/domain/qoe_log.dart';",
        "import 'a.dart' if (dart.library.io) "
            "'package:skystream/features/player/domain/qoe_log.dart';",
      ]) {
        expect(_rules(check({home: source})), [
          'player-import',
        ], reason: source);
      }
      // `lib/features/player_stats/` is another feature, not the player.
      expect(
        _rules(
          check({
            home:
                "import 'package:skystream/features/player_stats/data/x.dart';",
          }),
        ),
        ['feature-barrel'],
      );
    });
  });

  group('packageViolations, further', () {
    PackageSpec spec(
      String name, {
      Set<String> deps = const {},
      Set<String> devDeps = const {},
      bool? flutterSdk,
    }) => PackageSpec(
      name: name,
      flutterSdk: flutterSdk ?? !_pureDart.contains(name),
      deps: deps,
      devDeps: devDeps,
    );
    List<Violation> checkPackage(PackageSpec s, [String source = '']) =>
        packageViolations({
          s.name: s,
        }, _files({'packages/${s.name}/lib/src/a.dart': source}));

    test('the direction table is spec 5.1, one row per member and engine', () {
      expect(kAllowedLocalDeps, {
        'nightfall': <String>{},
        'sky_core': <String>{},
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
        'sky_player_platform_interface': <String>{},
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
      });
      expect(
        kAllowedLocalDeps.keys,
        unorderedEquals([...kWorkspacePackages, ...kPlayerEnginePackages]),
      );
    });

    test('a member lists third-party packages and its row, no other local one', () {
      // `skystream` and `flutter_torrent_server` are in no row.
      const local = [
        ...kWorkspacePackages,
        ...kPlayerEnginePackages,
        ...kKeptPackages,
        'skystream',
      ];
      for (final MapEntry(key: member, value: row)
          in kAllowedLocalDeps.entries) {
        for (final dep in local) {
          expect(
            _rules(checkPackage(spec(member, deps: {dep}))),
            row.contains(dep) ? isEmpty : ['package-deps'],
            reason: '$member lists $dep',
          );
        }
        expect(
          checkPackage(spec(member, deps: {'flutter', 'dio'})),
          isEmpty,
          reason: member,
        );
      }
      // The finding names the member's pubspec, which has no line to point at.
      final v = checkPackage(spec('sky_net', deps: {'sky_data'})).single;
      expect(v.path, 'packages/sky_net/pubspec.yaml');
      expect(
        v.toString(),
        startsWith('package-deps packages/sky_net/pubspec.yaml  '),
      );
      // A package with no row lists no local package.
      expect(_rules(checkPackage(spec('sky_unlisted', deps: {'sky_core'}))), [
        'package-deps',
      ]);
    });

    test('the pure Dart members stay off the Flutter SDK, package:flutter and '
        'dart:ui', () {
      for (final pure in _pureDart) {
        expect(_rules(checkPackage(spec(pure, flutterSdk: true))), [
          'package-deps',
        ], reason: pure);
        expect(checkPackage(spec(pure)), isEmpty, reason: pure);
        for (final deps in [
          <String>{},
          {'flutter'},
        ]) {
          for (final uri in ['package:flutter/widgets.dart', 'dart:ui']) {
            expect(
              _rules(checkPackage(spec(pure, deps: deps), "import '$uri';")),
              ['package-imports'],
              reason: '$pure, $uri, dependencies $deps',
            );
          }
        }
      }
      for (final member in kWorkspacePackages.toSet().difference(_pureDart)) {
        expect(
          checkPackage(
            spec(member, deps: {'flutter'}),
            "import 'package:flutter/widgets.dart';\nimport 'dart:ui';",
          ),
          isEmpty,
          reason: member,
        );
      }
    });

    test(
      'a library file imports its package, its dependencies and its files',
      () {
        final net = spec(
          'sky_net',
          deps: {'sky_core', 'flutter'},
          devDeps: {'flutter_test'},
        );
        expect(
          checkPackage(
            net,
            [
              "import 'package:sky_net/src/b.dart';",
              "import 'package:sky_core/sky_core.dart';",
              "import 'package:flutter/widgets.dart';",
              "import 'b.dart';",
              "import '../sky_net.dart';",
              "import 'dart:async';",
            ].join('\n'),
          ),
          isEmpty,
        );
        for (final uri in [
          'package:sky_data/sky_data.dart', // a member it does not list
          'package:flutter_test/flutter_test.dart', // a dev dependency
          'package:dio/dio.dart',
          'package:skystream/core/storage/storage_service.dart',
        ]) {
          expect(_rules(checkPackage(net, "import '$uri';")), [
            'package-imports',
          ], reason: uri);
        }
        for (final source in [
          "export 'package:dio/dio.dart';",
          "import 'b.dart' if (dart.library.io) 'package:dio/io.dart';",
        ]) {
          expect(_rules(checkPackage(net, source)), [
            'package-imports',
          ], reason: source);
        }
        expect(
          checkPackage(net, "\n\nimport 'package:dio/dio.dart';").single.line,
          3,
        );
        // A member's other files, and the files of a member that is not among
        // the specs, are skipped.
        expect(
          packageViolations(
            {'sky_net': net},
            _files({
              'packages/sky_net/test/a_test.dart':
                  "import 'package:dio/dio.dart';",
              'packages/sky_data/lib/a.dart': "import 'package:dio/dio.dart';",
            }),
          ),
          isEmpty,
        );
      },
    );

    test('sky_test is a dev dependency in the root and in every member', () {
      final v = sharedTestPackageViolations(
        spec('skystream', deps: {'sky_test'}),
        {
          'sky_net': spec('sky_net', deps: {'sky_core', 'sky_test'}),
          'sky_data': spec('sky_data', devDeps: {'sky_test'}),
        },
      );
      expect(v.map((x) => x.path), [
        'pubspec.yaml',
        'packages/sky_net/pubspec.yaml',
      ]);
      expect(_rules(v), ['package-deps', 'package-deps']);
      expect(v.first.toString(), startsWith('package-deps pubspec.yaml  '));
      expect(
        sharedTestPackageViolations(spec('skystream', devDeps: {'sky_test'}), {
          'sky_net': spec('sky_net', devDeps: {'sky_test'}),
        }),
        isEmpty,
      );
    });
  });

  group('the readers', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('layering_'));
    tearDown(() => dir.deleteSync(recursive: true));

    PackageSpec read(String pubspec) => readPackageSpec(
      (File('${dir.path}/pubspec.yaml')..writeAsStringSync(pubspec)).path,
    );

    test(
      'readPackageSpec reads the name, both dependency lists and the SDK',
      () {
        final app = read('''
name: app
environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
  sky_core: ^0.1.0
  challenge_browser:
    path: ../challenge_browser
dev_dependencies:
  test: ^1.26.0
''');
        expect(
          [app.name, app.deps, app.devDeps, app.flutterSdk],
          [
            'app',
            {'flutter', 'sky_core', 'challenge_browser'},
            {'test'},
            true,
          ],
        );
        // The SDK, from either list or from the environment.
        expect(
          read(
            'name: a\ndev_dependencies:\n  flutter_test:\n    sdk: flutter\n',
          ).flutterSdk,
          isTrue,
        );
        expect(
          read('name: a\nenvironment:\n  sdk: ^3.13.0\n  flutter: ">=3.0.0"\n')
              .flutterSdk,
          isTrue,
        );
        // Path and hosted dependencies are not the SDK.
        final pure = read('''
name: pure
environment:
  sdk: ^3.13.0
dependencies:
  path: ^1.9.0
  sky_core:
    path: ../sky_core
dev_dependencies:
  test: ^1.26.0
''');
        expect(
          [pure.deps, pure.devDeps, pure.flutterSdk],
          [
            {'path', 'sky_core'},
            {'test'},
            false,
          ],
        );
        // A pubspec without lists, or with an empty one.
        for (final pubspec in ['name: bare\n', 'name: bare\ndependencies:\n']) {
          final bare = read(pubspec);
          expect(
            [bare.deps, bare.devDeps, bare.flutterSdk],
            [isEmpty, isEmpty, false],
          );
        }
      },
    );
  });
}
