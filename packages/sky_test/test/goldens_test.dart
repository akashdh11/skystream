import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:typed_data' show Uint8List;
import 'dart:ui';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFonts, loadNfFonts;
import 'package:sky_test/goldens.dart';

/// The two solid colours of the kit that are closest, 3 steps apart: a card's
/// surface and a sheet's.
const _surface = Color(0xFF0D0D0D), _sheet = Color(0xFF101010);

final _golden = Uri.parse('goldens/page.png');

/// A PNG of a page in [_surface] with what [draw] puts on it.
Future<Uint8List> _page([
  void Function(Canvas canvas)? draw,
  int width = 320,
  int height = 180,
]) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(_surface, BlendMode.src);
  draw?.call(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final png = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  return png!.buffer.asUint8List();
}

/// Fills [rect] with [color], alpha included, whatever is below it.
void _fill(Canvas canvas, Rect rect, Color color) => canvas.drawRect(
  rect,
  Paint()
    ..color = color
    ..blendMode = BlendMode.src,
);

/// Sets [text] in the kit's own type, 14 high.
void _write(Canvas canvas, String text) {
  final builder =
      ParagraphBuilder(
          ParagraphStyle(fontFamily: NfFonts.qualifiedFamily, fontSize: 14),
        )
        ..pushStyle(TextStyle(color: const Color(0xFFF5F5F5)))
        ..addText(text);
  final paragraph = builder.build()
    ..layout(const ParagraphConstraints(width: 300));
  canvas.drawParagraph(paragraph, const Offset(900, 500));
  paragraph.dispose();
}

void main() {
  group('skipGoldens', () {
    test('goldens run on ARM Linux alone, of all the platforms Dart knows', () {
      expect(
        [
          for (final abi in Abi.values)
            if (goldensRunOn(abi)) '$abi',
        ],
        ['linux_arm64'],
      );
    });

    test('it goes by the platform the test runs on', () {
      // Dart's version ends with it: `... on "macos_arm64"`.
      expect(skipGoldens, !Platform.version.endsWith('"linux_arm64"'));
    });
  });

  group('NearGoldenComparator', () {
    late Directory folder;
    late NearGoldenComparator comparator;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('goldens_');
      addTearDown(() => folder.deleteSync(recursive: true));
      comparator = NearGoldenComparator(folder.uri.resolve('page_test.dart'));
    });

    /// What [by] says against [picture] when [master] is its master, or null
    /// when it passes.
    Future<String?> failure(
      Uint8List picture, {
      required Uint8List master,
      LocalFileComparator? by,
    }) async {
      final comparing = by ?? comparator;
      await comparing.update(_golden, master);
      try {
        expect(await comparing.compare(picture, _golden), isTrue);
        return null;
      } on FlutterError catch (error) {
        return error.message;
      }
    }

    test('the same picture passes', () async {
      expect(await failure(await _page(), master: await _page()), isNull);
    });

    test('a picture passes with every pixel 2 steps off in every channel, '
        'and leaves no images', () async {
      final near = await _page(
        (canvas) => canvas.drawColor(const Color(0xFF0F0B0F), BlendMode.src),
      );
      expect(await failure(near, master: await _page()), isNull);
      expect(Directory('${folder.path}/failures').existsSync(), isFalse);
    });

    for (final (channel, color) in const [
      ('red', Color(0xFF100D0D)),
      ('green', Color(0xFF0D0A0D)),
      ('blue', Color(0xFF0D0D10)),
    ]) {
      test('one pixel of two million fails, 3 steps off in $channel', () async {
        final far = await _page(
          (canvas) =>
              _fill(canvas, const Rect.fromLTWH(1919, 1079, 1, 1), color),
          1920,
          1080,
        );
        expect(
          await failure(far, master: await _page(null, 1920, 1080)),
          contains(
            '1 of 2073600 pixels differ by more than 2 steps of 255, by 3 at '
            'most, in the 1 x 1 rectangle at (1919, 1079).',
          ),
        );
      });
    }

    test('one that is 3 steps more transparent fails', () async {
      Future<Uint8List> page(int alpha) => _page(
        (canvas) =>
            canvas.drawColor(Color.fromARGB(alpha, 0, 0, 0), BlendMode.src),
      );
      expect(await failure(await page(253), master: await page(255)), isNull);
      expect(
        await failure(await page(252), master: await page(255)),
        contains('57600 of 57600 pixels'),
      );
    });

    test('an edge that moved by one pixel fails, between the two colours of '
        'the kit that are closest', () async {
      const card = Rect.fromLTWH(40, 30, 200, 100);
      expect(
        await failure(
          await _page((canvas) => _fill(canvas, card.translate(1, 0), _sheet)),
          master: await _page((canvas) => _fill(canvas, card, _sheet)),
        ),
        // The column it left and the column it took.
        contains(
          '200 of 57600 pixels differ by more than 2 steps of 255, by 3 at '
          'most, in the 201 x 100 rectangle at (40, 30).',
        ),
      );
    });

    test('a colour token drawn for another fails, for every two solid '
        'colours of the kit', () async {
      final tokens = File('../nightfall/lib/src/tokens/nf_colors.dart');
      final colors = {
        for (final m in RegExp(
          r'\bColor\(0xFF([0-9A-F]{6})\)',
        ).allMatches(tokens.readAsStringSync()))
          int.parse(m[1]!, radix: 16),
      }.toList();
      expect(colors, containsAll([0x0D0D0D, 0x101010]));
      expect(colors.length, greaterThan(15));

      int apart(int a, int b) => [
        for (final shift in const [16, 8, 0])
          ((a >> shift & 0xFF) - (b >> shift & 0xFF)).abs(),
      ].reduce((most, steps) => steps > most ? steps : most);
      expect(
        [
          for (final (i, a) in colors.indexed)
            for (final b in colors.skip(i + 1))
              if (apart(a, b) <= kGoldenSteps)
                '${a.toRadixString(16)} and ${b.toRadixString(16)}',
        ],
        isEmpty,
        reason: 'a golden would pass with one of these drawn for the other',
      );
    });

    test('a missing glyph fails: the full stop of one line on a TV', () async {
      // The fonts are the kit's assets, which the binding reads.
      TestWidgetsFlutterBinding.ensureInitialized();
      await loadNfFonts();
      final failed = await failure(
        await _page((canvas) => _write(canvas, 'Nothing here yet'), 1920, 1080),
        master: await _page(
          (canvas) => _write(canvas, 'Nothing here yet.'),
          1920,
          1080,
        ),
      );
      expect(failed, contains(' of 2073600 pixels differ'));
      final pixels = RegExp(r'(\d+) of 2073600').firstMatch(failed!)!;
      // Far below any share of a picture one could call small.
      expect(int.parse(pixels[1]!), inInclusiveRange(1, 20));
    });

    test('another size fails, in the words and with the images of Flutter\'s '
        'own comparator', () async {
      final taller = await _page(null, 320, 181);
      final failed = await failure(taller, master: await _page());
      expect(
        failed,
        allOf(
          contains('image sizes do not match'),
          contains('Master Image: 320 X 180'),
          contains('Test Image: 320 X 181'),
        ),
      );
      expect(await failure(await _page(), master: taller), isNotNull);
    });

    test('a failure names the golden and the folder of its images, which are '
        "those of Flutter's own comparator", () async {
      const card = Rect.fromLTWH(40, 30, 200, 100);
      final master = await _page();
      final picture = await _page((canvas) => _fill(canvas, card, _sheet));
      final failed = await failure(picture, master: master);
      expect(
        failed,
        allOf(
          startsWith('Golden "goldens/page.png": Pixel test failed, '),
          endsWith('Failure feedback can be found at ${folder.path}/failures'),
        ),
      );

      final exact = Directory('${folder.path}/exact')..createSync();
      expect(
        await failure(
          picture,
          master: master,
          by: LocalFileComparator(exact.uri.resolve('page_test.dart')),
        ),
        contains('diff detected'),
      );
      Map<String, List<int>> images(Directory folder) => {
        for (final file in Directory('${folder.path}/failures').listSync())
          file.uri.pathSegments.last: (file as File).readAsBytesSync(),
      };
      expect(images(folder), images(exact));
      expect(images(folder).keys, {
        'page_masterImage.png',
        'page_testImage.png',
        'page_maskedDiff.png',
        'page_isolatedDiff.png',
      });
    });

    test('a golden with no master fails', () async {
      await expectLater(
        comparator.compare(await _page(), _golden),
        throwsA(
          isA<TestFailure>().having(
            (failure) => failure.message,
            'message',
            contains('non-existent file: "goldens/page.png"'),
          ),
        ),
      );
    });

    test('an empty master fails', () async {
      expect(
        await failure(await _page(), master: Uint8List(0)),
        contains('Pixel test failed'),
      );
    });
  });

  group('useNearGoldenComparator', () {
    final flutters = LocalFileComparator(
      Uri.parse('file:///app/test/features/player/panel_test.dart'),
    );

    /// The comparator in place after the call, when [before] was.
    GoldenFileComparator after(GoldenFileComparator before, {String? except}) {
      final mine = goldenFileComparator;
      addTearDown(() => goldenFileComparator = mine);
      goldenFileComparator = before;
      useNearGoldenComparator(except: except);
      return goldenFileComparator;
    }

    test("it takes the place of Flutter's own, in the same folder", () {
      expect(
        after(flutters),
        isA<NearGoldenComparator>().having(
          (comparator) => comparator.basedir,
          'basedir',
          flutters.basedir,
        ),
      );
    });

    test('it leaves any other comparator in place', () {
      final other = TrivialComparator();
      expect(after(other), same(other));
    });

    test('it leaves the tests of one folder, and of those in it, alone', () {
      const player = 'test/features/player';
      expect(after(flutters, except: player), same(flutters));
      expect(after(flutters, except: 'test/features'), same(flutters));
      expect(
        after(flutters, except: 'test/features/play'),
        isA<NearGoldenComparator>(),
      );
    });
  });
}

/// A comparator of a test's own.
class TrivialComparator extends GoldenFileComparator {
  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async => true;

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) async {}
}
