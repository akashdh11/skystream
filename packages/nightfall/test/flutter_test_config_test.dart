import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFonts;
import 'package:sky_test/goldens.dart' show NearGoldenComparator;

import 'flutter_test_config.dart';
import 'support/kit_harness.dart';

void main() {
  test("the kit's goldens are compared nearly, beside their test file", () {
    expect(
      goldenFileComparator,
      isA<NearGoldenComparator>().having(
        (comparator) => comparator.basedir,
        'basedir',
        Directory('test').absolute.uri,
      ),
    );
  });

  test('Instrument Sans is loaded before the first test runs', () {
    // The advance of an "H" at weight 400 is 736 units of 1000; Ahem, which
    // stands in for a font that is not loaded, would answer 1000.
    final painter = TextPainter(
      text: const TextSpan(
        text: 'H',
        style: TextStyle(fontFamily: NfFonts.qualifiedFamily, fontSize: 1000),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(painter.width, closeTo(736, 0.5));
    painter.dispose();
  });

  testWidgets(
    'the Material Icons font is loaded: an icon draws its glyph, not a block',
    (tester) async {
      // Without the font every icon is the same block, so two icons that differ
      // show it is there.
      Future<List<int>> draw(IconData icon) async {
        final boundary = GlobalKey();
        await pumpKit(
          tester,
          Center(
            child: RepaintBoundary(
              key: boundary,
              child: Icon(icon, size: 48, color: const Color(0xFFFFFFFF)),
            ),
          ),
        );
        return (await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final pixels = await image.toByteData();
          image.dispose();
          return pixels!.buffer.asUint8List().toList();
        }))!;
      }

      final close = await draw(Icons.close);
      final check = await draw(Icons.check);
      expect(close.any((byte) => byte != 0), isTrue, reason: 'it draws');
      expect(listEquals(close, check), isFalse, reason: 'two glyphs');
    },
  );

  group('findMaterialIconsFont', () {
    late Directory tmp;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('nf_sdk_');
      addTearDown(() => tmp.deleteSync(recursive: true));
    });

    /// A Flutter SDK folder holding the font, and where its test runner is.
    ({String root, String runner}) sdk(String name) {
      final root = '${tmp.path}/$name';
      File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
          .createSync(recursive: true);
      return (
        root: root,
        runner: '$root/bin/cache/artifacts/engine/linux-x64/flutter_tester',
      );
    }

    test('FLUTTER_ROOT comes first', () {
      final mine = sdk('mine'), other = sdk('other');
      final found = findMaterialIconsFont(
        environment: {'FLUTTER_ROOT': mine.root},
        executable: other.runner,
      );
      expect(found!.path, startsWith(mine.root));
      expect(found.path, endsWith('MaterialIcons-Regular.otf'));
    });

    test('else it is found from the test runner\'s own path', () {
      final theirs = sdk('theirs');
      for (final environment in [
        <String, String>{},
        {'FLUTTER_ROOT': ''},
        {'FLUTTER_ROOT': '${tmp.path}/not-an-sdk'},
      ]) {
        final found = findMaterialIconsFont(
          environment: environment,
          executable: theirs.runner,
        );
        expect(found?.path, startsWith(theirs.root), reason: '$environment');
      }
    });

    test('it is null when neither place has the font', () {
      expect(
        findMaterialIconsFont(
          environment: {'FLUTTER_ROOT': '${tmp.path}/none'},
          executable: '${tmp.path}/elsewhere/bin/flutter_tester',
        ),
        isNull,
      );
    });

    test('in this run, both ways reach the font of the SDK that runs it', () {
      final viaRoot = findMaterialIconsFont();
      final viaRunner = findMaterialIconsFont(
        environment: const <String, String>{},
      );
      expect(viaRoot, isNotNull);
      expect(viaRunner, isNotNull);
      expect(
        viaRunner!.resolveSymbolicLinksSync(),
        viaRoot!.resolveSymbolicLinksSync(),
      );
    });
  });
}
