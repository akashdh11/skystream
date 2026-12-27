import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show RawImage, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
// What the widget records with, and reads a frame with, is the kit's own, and
// not exported.
import 'package:nightfall/src/artwork/decode_audit.dart'
    show pictureOfFrame, recordArtworkDecode;

ArtworkDecodeRecord record({
  String url = 'https://img.example/p.png',
  ArtworkKind kind = ArtworkKind.poster,
  Size box = const Size(112, 168),
  double devicePixelRatio = 3,
  BoxFit fit = BoxFit.cover,
  Size decoded = const Size(347, 520),
}) => ArtworkDecodeRecord(
  url: url,
  kind: kind,
  box: box,
  devicePixelRatio: devicePixelRatio,
  fit: fit,
  requestedWidth: decoded.width.toInt(),
  decoded: decoded,
);

void main() {
  setUp(() {
    ArtworkDecodeAudit.recording = false;
    ArtworkDecodeAudit.clear();
  });
  tearDown(() {
    ArtworkDecodeAudit.recording = false;
    ArtworkDecodeAudit.clear();
  });

  group('excess: decoded pixels per painted pixel, along the fitted axis', () {
    test('cover: the decode against the box in device pixels', () {
      // 112 × 168 dp at density 3 is 336 × 504 px. The decode is 347 × 520.
      expect(record().excess, closeTo(520 / 504, 1e-9));
      // A decode that is exactly the drawn size costs nothing.
      expect(record(decoded: const Size(336, 504)).excess, closeTo(1, 1e-9));
    });

    test('cover of a source of another shape: what is drawn is the part that shows', () {
      // A 16:9 source of 896 × 504 in a 2:3 box of 336 × 504: the box shows the
      // 336 × 504 middle of it, so one decoded pixel is one painted pixel.
      expect(record(decoded: const Size(896, 504)).excess, closeTo(1, 1e-9));
    });

    test('contain: the picture is smaller than its box, and the decode is read against the picture', () {
      // A logo in a 240 × 96 dp box at density 2 (480 × 192 px), decoded 500 × 200:
      // it fills the box exactly.
      expect(
        record(
          kind: ArtworkKind.logo,
          box: const Size(240, 96),
          devicePixelRatio: 2,
          fit: BoxFit.contain,
          decoded: const Size(500, 200),
        ).excess,
        closeTo(500 / 480, 1e-9),
      );
      // Decoded 300 × 200 in the same box: contain draws it 288 × 192, and 300
      // pixels go to 288.
      expect(
        record(
          kind: ArtworkKind.logo,
          box: const Size(240, 96),
          devicePixelRatio: 2,
          fit: BoxFit.contain,
          decoded: const Size(300, 200),
        ).excess,
        closeTo(200 / 192, 1e-9),
      );
    });

    test('a decode smaller than the box (an upscale) is under 1', () {
      expect(
        record(decoded: const Size(100, 150)).excess,
        closeTo(100 / 336, 1e-9),
      );
    });

    test('fill is read on the worse of its two axes', () {
      // 400 × 300 decoded into 400 × 200 px: 1 across and 1.5 down.
      expect(
        record(
          box: const Size(200, 100),
          devicePixelRatio: 2,
          fit: BoxFit.fill,
          decoded: const Size(400, 300),
        ).excess,
        closeTo(1.5, 1e-9),
      );
    });

    test('none draws the pixels as they are, and scaleDown shrinks what is too big', () {
      expect(
        record(
          box: const Size(100, 100),
          devicePixelRatio: 1,
          fit: BoxFit.none,
          decoded: const Size(80, 60),
        ).excess,
        1.0,
      );
      expect(
        record(
          box: const Size(200, 100),
          devicePixelRatio: 1,
          fit: BoxFit.scaleDown,
          decoded: const Size(600, 300),
        ).excess,
        closeTo(3, 1e-9),
      );
    });

    test('a decode of nothing costs nothing, whatever the box', () {
      expect(record(decoded: Size.zero).excess, 0);
      expect(record(decoded: Size.zero, box: Size.zero).excess, 0);
    });

    test('a box with no area draws nothing, so any pixels decoded for it are all excess', () {
      expect(record(box: Size.zero).excess, double.infinity);
    });
  });

  group('the log', () {
    test(
      'records nothing while it is off, and what it is given while it is on',
      () {
        recordArtworkDecode(record(url: 'a'));
        expect(ArtworkDecodeAudit.records, isEmpty);
        ArtworkDecodeAudit.recording = true;
        recordArtworkDecode(record(url: 'b'));
        recordArtworkDecode(record(url: 'c'));
        expect([for (final r in ArtworkDecodeAudit.records) r.url], ['b', 'c']);
        // Off again, and what was recorded stays.
        ArtworkDecodeAudit.recording = false;
        recordArtworkDecode(record(url: 'd'));
        expect([for (final r in ArtworkDecodeAudit.records) r.url], ['b', 'c']);
      },
    );

    test('clear empties it', () {
      ArtworkDecodeAudit.recording = true;
      recordArtworkDecode(record());
      ArtworkDecodeAudit.clear();
      expect(ArtworkDecodeAudit.records, isEmpty);
    });

    test('it keeps the newest 2,000', () {
      ArtworkDecodeAudit.recording = true;
      for (var i = 0; i < 2005; i++) {
        recordArtworkDecode(record(url: 'u$i'));
      }
      final urls = [for (final r in ArtworkDecodeAudit.records) r.url];
      expect([urls.length, urls.first, urls.last], [2000, 'u5', 'u2004']);
    });

    test('records is a snapshot that nobody can change', () {
      ArtworkDecodeAudit.recording = true;
      recordArtworkDecode(record(url: 'a'));
      final snapshot = ArtworkDecodeAudit.records;
      expect(() => snapshot.add(record()), throwsUnsupportedError);
      recordArtworkDecode(record(url: 'b'));
      expect(snapshot.map((r) => r.url), ['a']);
      expect(ArtworkDecodeAudit.records.map((r) => r.url), ['a', 'b']);
    });
  });

  // 1F-3 fix round 1, item 6: the audit reads the picture off the frame that an
  // `Image` hands its frame builder, and a frame that is something else must not
  // pass without a sound.
  group('the picture of a frame', () {
    testWidgets(
      'is what the RawImage draws, and nothing before the image has one',
      (tester) async {
        final picture = (await tester.runAsync(
          () => createTestImage(width: 3, height: 4, cache: false),
        ))!;
        addTearDown(picture.dispose);
        expect(pictureOfFrame(RawImage(image: picture)), same(picture));
        expect(pictureOfFrame(const RawImage()), isNull);
      },
    );

    test('a frame that is anything else fails in a debug build, and names what it is', () {
      expect(
        () => pictureOfFrame(const SizedBox()),
        throwsA(
          isA<AssertionError>().having(
            (e) => e.message.toString(),
            'message',
            contains('SizedBox'),
          ),
        ),
      );
    });
  });

  test('a record prints what it is about', () {
    final text = record().toString();
    expect(
      [text.contains('https://img.example/p.png'), text.contains('poster')],
      [true, true],
      reason: text,
    );
  });
}
