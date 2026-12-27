import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/purity_scan.dart';

/// The purity of kit, overlay and artwork code (1C-5, 1F Ruling 8): no raw
/// colour, no geometry that reads left and right, no prose, no `MediaQuery.of`,
/// no `Icons.` outside the glyph catalogue. The scan itself is
/// `support/purity_scan.dart`.
void main() {
  test('the scan catches colour literals, non-directional geometry, prose and MediaQuery.of', () {
    for (final bad in [
      'const p = EdgeInsets.only(left: 8);',
      'EdgeInsets.fromLTRB(1, 2, 3, 4)',
      'Alignment.centerLeft',
      'TextAlign.right',
      'BorderRadius.only(topLeft: r)',
      'Positioned(left: 0, child: x)',
      'final c = Color(0xFF000000);',
      'Colors.white',
      "Text('Play now')",
      'MediaQuery.of(context)',
      'Icons.close',
    ]) {
      expect(
        findPurityViolations('lib/src/kit/x.dart', bad),
        hasLength(1),
        reason: bad,
      );
    }
    expect(
      findPurityViolations(
        'lib/src/kit/x.dart',
        "const k = ValueKey('nf.surface'); // Color(0xFF000000)",
      ),
      isEmpty,
    );
    expect(
      findPurityViolations('lib/src/kit/icons/nf_icons.dart', 'Icons.close'),
      isEmpty,
    );
    expect(
      findPurityViolations('lib/src/kit/x.dart', 'Colors.transparent'),
      isEmpty,
    );
  });
  test('kit, overlay and artwork code is clean', () {
    final hits = [
      for (final f in dartFilesUnder([
        'lib/src/kit',
        'lib/src/overlays',
        'lib/src/artwork',
      ]))
        ...findPurityViolations(f.path, f.readAsStringSync()),
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  // Beyond the brief: the rules its loop leaves open, and the scan itself.

  List<String> scan(String source, {String path = 'lib/src/kit/x.dart'}) =>
      findPurityViolations(path, source);

  test('the forms the rules allow pass', () {
    for (final fine in [
      'EdgeInsets.all(8)',
      'EdgeInsets.symmetric(horizontal: 8)',
      'EdgeInsets.zero',
      'EdgeInsetsDirectional.only(start: 8)',
      'EdgeInsetsDirectional.fromSTEB(1, 2, 3, 4)',
      'BorderRadius.circular(8)',
      'BorderRadius.all(Radius.circular(8))',
      'BorderRadius.vertical(top: r)',
      'BorderRadiusDirectional.only(topStart: r)',
      'Alignment.center',
      'Alignment.topCenter',
      'Alignment.bottomCenter',
      'AlignmentDirectional.centerStart',
      'AlignmentDirectional.bottomEnd',
      'TextAlign.start',
      'TextAlign.end',
      'TextAlign.center',
      'Positioned.fill(child: x)',
      'Positioned.fromRect(rect: r, child: x)',
      'Positioned(top: 0, child: x)',
      'PositionedDirectional(start: 0, child: x)',
      // The `left:` and `right:` belong to the call inside.
      'Positioned(top: 0, child: Foo(left: 1, right: 2))',
      'Foo(a: Positioned(top: 0, child: x), left: 1)',
      'MediaQuery.sizeOf(context)',
      'NfIcons.close',
      'Colors.transparent',
      'Colors.transparent.withValues(alpha: 0.5)',
      // Colours made from other colours are not literals.
      'Color.alphaBlend(a, b)',
      'Color.lerp(a, b, t)',
      'ColorScheme.fromSeed(seedColor: c)',
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  test('every other left, right and raw colour form is caught', () {
    for (final bad in [
      'Alignment.topLeft',
      'Alignment.bottomRight',
      'Alignment.centerRight',
      'TextAlign.left',
      'BorderRadius.horizontal(left: r)',
      'Color.fromARGB(255, 0, 0, 0)',
      'Color.fromRGBO(0, 0, 0, 1)',
      // The newer raw constructor, banned like the others (1C Ruling 46).
      'Color.from(alpha: 1, red: 0, green: 0, blue: 0)',
      'const Color.from(alpha: 1, red: 0, green: 0, blue: 0)',
      'const Color(0x80000000)',
      'Colors.red.shade100',
      'Positioned(right: 0, child: x)',
      'Positioned(top: 1, left: 2, child: x)',
      'Positioned(\n  top: 1,\n  right: 2,\n  child: x,\n)',
      // One call, one finding, however many sides it names.
      'Positioned(left: 0, right: 0, child: x)',
      'Positioned(top: 0, child: Positioned(left: 1, child: x))',
      // The call inside has closed by the time `left:` comes.
      'Positioned(child: Foo(a: 1), left: 0)',
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
  });

  test('there is one finding for each match, naming the file and the line', () {
    final found = scan(
      'final a = Colors.red;\n\nfinal b = Colors.blue;',
      path: 'lib/src/kit/a.dart',
    );
    expect(found, hasLength(2));
    expect(found[0], startsWith('lib/src/kit/a.dart:1: '));
    expect(found[1], startsWith('lib/src/kit/a.dart:3: '));
    expect(
      scan('Colors.red; EdgeInsets.only(left: 1); Icons.add'),
      hasLength(3),
    );
  });

  test('comments are not code, nested block comments included', () {
    for (final quiet in [
      '// Colors.red',
      '/// Use [Icons.close], not EdgeInsets.only(left: 8).',
      '/* Alignment.topLeft */',
      '/* outer /* inner Colors.red */ still a comment Colors.blue */',
      'final x = 1; // MediaQuery.of(context)',
      '/*\n * Color(0xFF000000)\n */',
    ]) {
      expect(scan(quiet), isEmpty, reason: quiet);
    }
    expect(scan('/* a */ Colors.red /* b */'), hasLength(1));
    expect(scan('/* one\ntwo */\nColors.red').single, contains(':3: '));
  });

  test('the inside of a string is not code, but an interpolation is', () {
    expect(scan("const s = 'Colors.red';"), isEmpty);
    expect(scan(r"const s = '${Colors.red}';"), hasLength(1));
    expect(scan(r"const s = '${f('x')}';"), isEmpty);
  });

  test('prose is a string with two or more words', () {
    for (final prose in [
      "Text('Play now')",
      'Text("Tap to retry")',
      "Text('''Two\nlines''')",
      r"Text(r'no $escapes here')",
      r"Text(r'$a $b')",
      r"Text('Play $title now')",
      r"Text('Can\'t load')",
      r'''Text("Say \"hi\" again")''',
      "Text('Hello, world!')",
      "Text('खेलें अब')",
      r"Text('${f('inner words')}')",
    ]) {
      expect(scan(prose), hasLength(1), reason: prose);
    }
  });

  test(
    'a key, an id, a path, a lone word or an interpolation alone is not prose',
    () {
      for (final quiet in [
        "Text('Play')",
        "ValueKey('nf.rail.\$id')",
        "ValueKey('nf.some words here')",
        "FocusStop(id: 'confirm.cancel')",
        r"FocusStop(id: '$id.viewAll')",
        r"FocusStop(id: 'menu.$index')",
        r"Text('$title, $message')",
        r"Text('$count items')",
        "Text(' · ')",
        "Text('…')",
        "Text('')",
        "Text('1 / 20')",
        "const header = 'Content-Type';",
        "import 'package:flutter/material.dart' show IconData;\n"
            "export 'src/adaptive/form_factor.dart';\n"
            "import 'a.dart'\n    if (dart.library.io) 'a_io.dart';\n"
            "part 'x.g.dart';",
      ]) {
        expect(scan(quiet), isEmpty, reason: quiet);
      }
    },
  );

  // The engine's own diagnostics, word for word: focus_engine.dart and
  // focus_memory.dart build their error as FlutterError.fromParts, with the
  // context described by describeElement.
  const engineError = r'''
throw FlutterError.fromParts(<DiagnosticsNode>[
  ErrorSummary('No FocusEngine found above this context.'),
  ErrorDescription(
    'FocusEngine.of() was called with a context that has no FocusEngine '
    'above it. The app builds one above its navigator, and pumpNf builds '
    'one for a test.',
  ),
  context.describeElement('The context used was'),
]);''';
  const memoryError = r'''
throw FlutterError.fromParts(<DiagnosticsNode>[
  ErrorSummary('No FocusEngine found above this context.'),
  ErrorDescription(
    'FocusMemory.of() was called with a context that has no FocusEngine '
    'above it. The focus memory is the engine\'s: the app builds one '
    'above its navigator, and pumpNf and pumpNfRouter build one for a '
    'test.',
  ),
  context.describeElement('The context used was'),
]);''';

  test('error messages, assert messages and debug labels may be prose', () {
    for (final fine in [
      "throw FlutterError('Not found in this tree');",
      "throw FlutterError('Wraps a long message '\n    'over two lines');",
      "FlutterError.fromParts([ErrorSummary('Two words'), "
          "ErrorDescription('Many more words here'), "
          "ErrorHint('Try this other way')]);",
      "assert(count > 0, 'count must be positive');",
      "assert(() { return true; }(), 'two words');",
      "FocusNode(debugLabel: 'NfButton focus')",
      "FocusNode(debugLabel: 'NfButton ' 'focus node')",
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  test(
    'so are FlutterError.fromParts and what describes a context (1C Ruling 46)',
    () {
      for (final fine in [
        // Anything inside fromParts is the error's text.
        "FlutterError.fromParts([DiagnosticsNode.message('Not found in this tree')]);",
        "FlutterError.fromParts([ErrorSummary('No engine above'), "
            "context.describeElement('The context used was')]);",
        "context.describeElement('The context used was')",
        "context.describeWidget('The widget was')",
        "context.describeOwnershipChain('The ownership chain was')",
        engineError,
        memoryError,
      ]) {
        expect(scan(fine), isEmpty, reason: fine);
      }
    },
  );

  test('those exemptions end with their call or argument', () {
    for (final bad in [
      "FlutterError('a b'); Text('Play now');",
      "assert(x); Text('Play now');",
      "FocusNode(debugLabel: 'a b', label: 'Play now')",
      "Text('see debugLabel: here now')",
      "context.describeElement('The context used was'); Text('Play now');",
      "FlutterError.fromParts([ErrorSummary('a b')]); Text('Play now');",
      // Not the engine's idiom, so their messages stay prose (1C Ruling 46).
      "StateError('Not found in this tree')",
      "ArgumentError('Not found in this tree')",
      "ArgumentError.value(x, 'name', 'must be positive')",
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
  });

  test('a toString body gets no exemption (1C Ruling 46)', () {
    for (final bad in [
      "String toString() => 'Foo with words';",
      "String toString() { return 'Foo with words'; }",
      r"String toString() => 'Foo $a is here';",
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
    // A kit class describes itself with debugFillProperties, or as code
    // reads, Name(field: $value), whose words are glued to its punctuation and
    // so are no words of prose.
    for (final fine in [
      r"String toString() => 'NfRingGeometry(black: $a..$b, white: $c..$d)';",
      "String toString() => 'NfRingGeometry';",
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  test('Icons. is allowed in the glyph catalogue by its path alone', () {
    for (final path in [
      'lib/src/kit/icons/nf_icons.dart',
      r'lib\src\kit\icons\nf_icons.dart',
      '/work/packages/nightfall/lib/src/kit/icons/nf_icons.dart',
    ]) {
      expect(scan('Icons.close', path: path), isEmpty, reason: path);
    }
    // Only that rule is waived there.
    expect(
      scan('Icons.close; Colors.red', path: 'lib/src/kit/icons/nf_icons.dart'),
      hasLength(1),
    );
    expect(
      scan('Icons.close', path: 'lib/src/kit/icons/other.dart'),
      hasLength(1),
    );
  });

  group('dartFilesUnder', () {
    test('lists the .dart files below the folders there are, in order', () {
      final root = Directory.systemTemp.createTempSync('nf_purity_');
      addTearDown(() => root.deleteSync(recursive: true));
      for (final file in [
        'kit/b.dart',
        'kit/a.dart',
        'kit/sub/c.dart',
        'kit/notes.txt',
      ]) {
        File('${root.path}/$file').createSync(recursive: true);
      }
      final found = dartFilesUnder([
        '${root.path}/kit',
        '${root.path}/overlays',
      ]);
      expect(
        [
          for (final f in found)
            f.path.replaceAll(r'\', '/').substring(root.path.length),
        ],
        ['/kit/a.dart', '/kit/b.dart', '/kit/sub/c.dart'],
      );
    });

    test(
      'finds the glyph catalogue from the package folder the tests run in',
      () {
        // The scan of the real tree would pass if it read nothing at all.
        expect(
          dartFilesUnder(['lib/src/kit'])
              .map((f) => f.path.replaceAll(r'\', '/')),
          contains('lib/src/kit/icons/nf_icons.dart'),
        );
      },
    );
  });

  // The 1C-5 review's backlog: what the scan did not see.

  test('Border( with a side, HSLColor and HSVColor, and a decimal Color( are caught', () {
    for (final bad in [
      'Border(left: side)',
      'const Border(right: BorderSide(width: 1), top: BorderSide(width: 1))',
      'HSLColor.fromAHSL(1, 0, 0, 0).toColor()',
      'HSVColor.fromAHSV(1, 0, 0, 0)',
      'const Color(4278190080)',
      'Color( 255 )',
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
    for (final fine in [
      'Border.all(color: c, width: w)',
      'Border(top: side, bottom: side)',
      'BorderDirectional(start: side, end: side)',
      'RoundedRectangleBorder(side: side)',
      'Border.fromBorderSide(side)',
      'MyColor(255)',
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  test('the dot shorthands of the banned names are caught: a leading dot, where the context knows the type (Rule 49)', () {
    for (final bad in [
      'Padding(padding: .only(left: 8))',
      'radius: .only(topRight: r)',
      'padding: .fromLTRB(1, 2, 3, 4)',
      'radius: .horizontal(left: r)',
      'color: .fromARGB(255, 0, 0, 0)',
      'color: .fromRGBO(0, 0, 0, 1)',
      'color: .from(alpha: 1, red: 0, green: 0, blue: 0)',
      'alignment: .centerLeft',
      'alignment: .topRight',
      'Align(alignment: .bottomLeft)',
      'textAlign: .left',
      'textAlign: .right',
      'return .left;',
      'x => .centerRight',
      'final a = [.left];',
      'switch (x) { case .left: break; }',
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
    // A conditional with a shorthand on each side is two.
    expect(scan('textAlign: rtl ? .right : .left'), hasLength(2));
  });

  test('a hairline names its width: a Border.all( or a BorderSide( with no width: is an implicit 1 dp, and is caught (1C Ruling 163)', () {
    for (final bad in [
      'Border.all(color: c)',
      'BorderSide(color: c)',
      'const BorderSide()',
      'Border.fromBorderSide(BorderSide(color: c.hairline))',
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
    for (final fine in [
      'Border.all(color: c, width: sizes.hairline)',
      'BorderSide(color: c, width: hairline)',
      'BorderSide.none',
      'Border.fromBorderSide(side)',
      'RoundedRectangleBorder(side: side)',
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  // The wave's re-review, P8 (1C Ruling 163): `const` before a shorthand, and
  // the shorthands whose type the code names as another.
  test('const before a dot shorthand is read: const .only(left: 8), const .centerLeft and const .fromARGB( are caught (P8)', () {
    for (final bad in [
      'Widget w = Padding(padding: const .only(left: 8), child: x);',
      'Color c = const .fromARGB(255, 0, 0, 0);',
      'AlignmentGeometry a = const .centerLeft;',
      'const EdgeInsets e = .only(left: 8);',
      'Widget w = Padding(padding: .only(left: 8), child: x);',
      'switch (d) { case .left: return 1; default: return 0; }',
      'Alignment f() { return .centerRight; }',
      'void f({AlignmentGeometry a = .centerLeft}) {}',
      'final l = <Alignment>[.topLeft];',
      'TextAlign t = .left;',
      'Color? c = .from(alpha: 1, red: 0, green: 0, blue: 0);',
      'final BorderRadiusGeometry r = .horizontal(left: r);',
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
  });

  test('a shorthand of a type the code names as another is not one of the banned: a typed .from(, .left or .fromLTRB(, and a .left passed by position (P8)', () {
    for (final fine in [
      'List<int> l = .from(other);',
      'final Map<String, int> m = .from(other);',
      'Set<int>? s = .from(other);',
      'AxisDirection d = .left;',
      'TraversalDirection t = .right;',
      'void f({AxisDirection d = .left}) {}',
      'final i = DirectionalFocusIntent(.left);',
      'move(.right)',
      'Rect r = .fromLTRB(0, 0, 1, 1);',
      'final x = rect.left;',
      'final p = Paint()..style = PaintingStyle.stroke;',
      'final l = List<int>.from(other);',
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  test('a member access is not a shorthand, nor are the directional ones', () {
    for (final fine in [
      'final x = rect.left;',
      'room.right - 2',
      'a?.left',
      'b!.right',
      'list[0].left',
      'f().right',
      "'abc'.length",
      'foo\n    .left',
      'x..left = 1',
      '[...lefts]',
      'List<int>.from(items)',
      'Map<String, int>.from(map)',
      'padding: .only(start: 8)',
      'radius: .only(topStart: r)',
      'alignment: .centerStart',
      'textAlign: .start',
      'EdgeInsetsDirectional.only(start: 8)',
      'color: Color.lerp(a, b, t)',
      'MyColor.from(x)',
      'final color = nf.colors.text1;',
      'Rect.fromLTWH(0, 0, 1, 1).left',
      'Offset(a.dx, b.left)',
    ]) {
      expect(scan(fine), isEmpty, reason: fine);
    }
  });

  test('an exemption is a name, not the start of one: describeElements( and FlutterErrorDetails( get none', () {
    for (final bad in [
      "context.describeElements('Two words here')",
      "FlutterErrorDetails(exception: e, library: 'two words here')",
      "assertive('Two words here')",
    ]) {
      expect(scan(bad), hasLength(1), reason: bad);
    }
    // And a colour of the app's own, `MyColor.from(`, is no colour literal.
    expect(scan('final c = MyColor.from(seed);'), isEmpty);
  });

  test('the kit-goldens workflow pins the Flutter the others pin, which is this one', () {
    // The goldens are drawn and compared by a workflow with a pin of its own:
    // with another Flutter they would not show the app the others build and
    // test (1C-5 review).
    const workflows = ['kit-goldens', 'ci', 'release', 'preview'];
    final pins = <String, String>{};
    for (final name in workflows) {
      final text = File('../../.github/workflows/$name.yml').readAsStringSync();
      final pinned = [
        for (final m in RegExp(
          r'^\s*FLUTTER_VERSION:\s*(\S+)\s*$',
          multiLine: true,
        ).allMatches(text))
          m[1]!,
      ];
      expect(pinned, hasLength(1), reason: '$name pins it once');
      pins[name] = pinned.single;
      // Every set-up of Flutter takes the pin, and none names its own.
      for (final m in RegExp(
        r'flutter-version:\s*(.+)$',
        multiLine: true,
      ).allMatches(text)) {
        expect(
          m[1]!.trim(),
          r'${{ env.FLUTTER_VERSION }}',
          reason: '$name: ${m[0]}',
        );
      }
    }
    expect(pins.values.toSet(), hasLength(1), reason: '$pins');
  });
}
