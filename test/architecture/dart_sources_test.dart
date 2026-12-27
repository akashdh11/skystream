import 'dart:io';

// The analyzer has its own `Directive`; this test names the guards' one.
import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';

void main() {
  group('resolveUri', () {
    test(
      'package:skystream lands under lib',
      () => expect(
        resolveUri('lib/a/b.dart', 'package:skystream/c/d.dart'),
        'lib/c/d.dart',
      ),
    );
    test(
      'a workspace package lands in its lib folder',
      () => expect(
        resolveUri('lib/a.dart', 'package:sky_core/sky_core.dart'),
        'packages/sky_core/lib/sky_core.dart',
      ),
    );
    test('other packages and dart: are not files', () {
      expect(
        resolveUri('lib/a.dart', 'package:go_router/go_router.dart'),
        'package:go_router',
      );
      expect(resolveUri('lib/a.dart', 'dart:io'), isNull);
    });
    test(
      'relative URIs resolve against the importing file',
      () => expect(
        resolveUri(
          'lib/features/home/presentation/home_screen.dart',
          '../../explore/data/x.dart',
        ),
        'lib/features/explore/data/x.dart',
      ),
    );
    test(
      'climbing above lib clamps at lib',
      () => expect(
        resolveUri(
          'lib/features/home/presentation/home_state.dart',
          '../../../../core/domain/entity/multimedia_item.dart',
        ),
        'lib/core/domain/entity/multimedia_item.dart',
      ),
    );
    test(
      'test files may climb to the repo root',
      () => expect(
        resolveUri(
          'test/integration_support/frame_watch_test.dart',
          '../../integration_test/cloudstream/frame_watch.dart',
        ),
        'integration_test/cloudstream/frame_watch.dart',
      ),
    );
  });
  group('directivesOf', () {
    test('a multi-line import with show and a prefix is one directive', () {
      final d = directivesOf(
        parseSource(
          'lib/a.dart',
          "import 'package:skystream/b.dart'\n    as b\n    show X, Y;\n",
        ),
      ).single;
      expect(
        [d.target, d.prefix, d.show, d.line],
        [
          'lib/b.dart',
          'b',
          ['X', 'Y'],
          1,
        ],
      ); // a list, not a record: records compare the show list by identity
    });
    test(
      'a conditional import yields every URI',
      () => expect(
        directivesOf(
          parseSource(
            'lib/a.dart',
            "import 'stub.dart' if (dart.library.io) 'io.dart';\n",
          ),
        ).map((d) => d.target),
        ['lib/stub.dart', 'lib/io.dart'],
      ),
    );
    test(
      'part directives and directives inside comments are not imports',
      () => expect(
        directivesOf(
          parseSource('lib/a.dart', "// import 'x.dart';\npart 'a.g.dart';\n"),
        ),
        isEmpty,
      ),
    );
  });

  // What the tests above leave unpinned: every workspace member as a package
  // root, the way the compiler stops a climb, every field of a directive, the
  // line of each URI, and reading what is not valid Dart or is on disk.
  group('resolveUri, further', () {
    test('every workspace member is a package rooted at its lib folder', () {
      for (final member in kWorkspacePackages) {
        expect(
          resolveUri('lib/a.dart', 'package:$member/$member.dart'),
          'packages/$member/lib/$member.dart',
          reason: member,
        );
        expect(
          resolveUri('packages/$member/lib/src/a.dart', '../../../../x.dart'),
          'packages/$member/lib/x.dart',
          reason: member,
        );
      }
    });
    test('a climb that stops at the package root does not re-enter lib', () {
      // The compiler stops the climb at `package:skystream/`, so this names
      // `lib/lib/c.dart`; a path normalised first would name `lib/c.dart`.
      expect(resolveUri('lib/a/b.dart', '../../lib/c.dart'), 'lib/lib/c.dart');
    });
  });
  group('directivesOf, further', () {
    String describe(Directive d) =>
        '${d.from}:${d.line} ${d.isExport ? 'export' : 'import'} ${d.uri}'
        ' -> ${d.target}, as ${d.prefix}, show ${d.show}, hide ${d.hide}';
    List<String> read(String source, {String path = 'lib/a.dart'}) => [
      for (final d in directivesOf(parseSource(path, source))) describe(d),
    ];

    test('imports and exports are read with every field, in source order', () {
      expect(
        read(
          "import 'b.dart';\n\nexport 'package:skystream/c.dart' hide Z;\n",
          path: 'lib/x/a.dart',
        ),
        [
          'lib/x/a.dart:1 import b.dart -> lib/x/b.dart,'
              ' as null, show null, hide []',
          'lib/x/a.dart:3 export package:skystream/c.dart -> lib/c.dart,'
              ' as null, show null, hide [Z]',
        ],
      );
    });
    test('conditional URIs have their own lines and share the rest', () {
      expect(
        read(
          "import 'a.dart'\n    if (dart.library.io) 'b.dart'\n"
          '    as x\n    show Y;\n',
        ),
        [
          'lib/a.dart:1 import a.dart -> lib/a.dart, as x, show [Y], hide []',
          'lib/a.dart:2 import b.dart -> lib/b.dart, as x, show [Y], hide []',
        ],
      );
    });
    test('invalid Dart still yields the directives it has', () {
      expect(
        read("import 'a.dart';\nimport 'x\${1}.dart';\nfinal y = Foo(;\n"),
        [
          'lib/a.dart:1 import a.dart -> lib/a.dart, as null, show null, hide []',
        ],
      );
    });
  });
  group('loadSources', () {
    test('reads and parses each path, in the order given', () {
      final dir = Directory.systemTemp.createTempSync('sources');
      addTearDown(() => dir.deleteSync(recursive: true));
      String write(String name, String text) {
        final file = File('${dir.path}/$name')..writeAsStringSync(text);
        return file.path;
      }

      final paths = [
        write('b.dart', "export 'c.dart';\n"),
        write('a.dart', "import 'b.dart';\n"),
      ];
      final files = loadSources(paths);
      expect(files.map((f) => f.path), paths);
      expect(files.map((f) => f.text), [
        "export 'c.dart';\n",
        "import 'b.dart';\n",
      ]);
      expect(files.map((f) => directivesOf(f).single.uri), [
        'c.dart',
        'b.dart',
      ]);
    });
  });
  // The names a guard reads off an unresolved tree, which the banned-API
  // guard and the focus-id guard share (plan 3B, Ruling 3B-57, M5).
  group('identifierChain, callPath and creationPath', () {
    /// The value of the first top-level variable of [code].
    Expression valueOf(String code) => parseSource('lib/a.dart', code)
        .unit
        .declarations
        .whereType<TopLevelVariableDeclaration>()
        .first
        .variables
        .variables
        .first
        .initializer!;

    test('identifierChain spells out a chain of plain names, and only one', () {
      expect(identifierChain(valueOf('final f = ui.ImageFilter.blur;')), [
        'ui',
        'ImageFilter',
        'blur',
      ]);
      expect(identifierChain(valueOf('final f = blur;')), ['blur']);
      expect(identifierChain(valueOf('final f = a().b;')), isNull);
      expect(identifierChain(null), isNull);
    });
    test('callPath spells out a call, its target first, while the target is '
        'plain names', () {
      MethodInvocation call(String code) => valueOf(code) as MethodInvocation;
      expect(callPath(call('final w = f(1);')), ['f']);
      expect(callPath(call('final w = nf.FocusGroup.new(id: i);')), [
        'nf',
        'FocusGroup',
        'new',
      ]);
      expect(
        callPath(call('final w = ScaffoldMessenger.of(c).showSnackBar(s);')),
        isNull,
      );
    });
    test('creationPath spells out a const or new expression, its prefix and '
        'its constructor included', () {
      InstanceCreationExpression creation(String code) =>
          valueOf(code) as InstanceCreationExpression;
      expect(
        creationPath(creation('final w = const nf.FocusGroup.new(id: i);')),
        ['nf', 'FocusGroup', 'new'],
      );
      expect(creationPath(creation('final w = new Opacity(opacity: 1);')), [
        'Opacity',
      ]);
    });
  });
}
