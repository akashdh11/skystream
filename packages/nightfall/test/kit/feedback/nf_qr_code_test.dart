import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:qr/qr.dart' show QrCode, QrImage, QrPayload;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;

const String _address = 'https://example.com/pin/EXAMPLE';
const String _name = 'QR code for this address';

/// What the pictures are taken of.
final GlobalKey _frame = GlobalKey();

/// A code on the page's black, [at] in a corner of it, on a screen with
/// [ratio] pixels to a logical one.
Widget _page({
  String data = _address,
  double size = 200,
  double ratio = 1,
  Offset at = Offset.zero,
}) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(devicePixelRatio: ratio),
    child: Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: _frame,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: Padding(
            padding: EdgeInsets.only(left: at.dx, top: at.dy),
            child: NfQrCode(data: data, size: size, semanticLabel: _name),
          ),
        ),
      ),
    ),
  ),
);

/// The picture of the page, as rows of how light each pixel is, from 0 to 255.
Future<List<List<int>>> _picture(WidgetTester tester, double ratio) async {
  final boundary =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final rows = [
      for (var y = 0; y < image.height; y++)
        [
          for (var x = 0; x < image.width; x++)
            data.getUint8((y * image.width + x) * 4),
        ],
    ];
    image.dispose();
    return rows;
  }))!;
}

/// The box round all dark pixels of [picture], away from its rounded corners.
({int left, int top, int right, int bottom}) _darkBox(
  List<List<int>> picture, {
  required int corner,
}) {
  var (left, top, right, bottom) = (1 << 30, 1 << 30, -1, -1);
  for (var y = corner; y < picture.length - corner; y++) {
    for (var x = corner; x < picture[y].length - corner; x++) {
      if (picture[y][x] > 127) continue;
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x + 1);
      bottom = math.max(bottom, y + 1);
    }
  }
  return (left: left, top: top, right: right, bottom: bottom);
}

/// The kit's QR code (plan 6E §5).
void main() {
  for (final (ratio, size) in const [
    (1.0, 200.0),
    (1.5, 200.0),
    (2.0, 220.0),
    (3.0, 200.0),
  ]) {
    testWidgets(
      'each dot is the one that the text has there, whole pixels wide, in a white border of four dots or more · $size at $ratio',
      (tester) async {
        await pumpKit(tester, _page(size: size, ratio: ratio));
        final picture = await _picture(tester, ratio);
        final grid = QrImage(QrCode(payload: QrPayload.fromString(_address)));
        final count = grid.moduleCount;
        final box = _darkBox(picture, corner: (12 * ratio).ceil());
        final width = box.right - box.left;
        expect(width, box.bottom - box.top, reason: 'it is a square');
        expect(width % count, 0, reason: 'a dot is whole pixels');
        final dot = width ~/ count;
        expect(dot, (size * ratio) ~/ (count + 8), reason: 'as large as fits');
        for (final edge in [
          box.left,
          box.top,
          picture.first.length - box.right,
          picture.length - box.bottom,
        ]) {
          expect(edge, greaterThanOrEqualTo(4 * dot));
        }
        final wrong = <String>[];
        for (var row = 0; row < count; row++) {
          for (var col = 0; col < count; col++) {
            final said = grid.isDark(row, col) ? 0 : 0xF5;
            for (var y = 0; y < dot; y++) {
              for (var x = 0; x < dot; x++) {
                final drawn =
                    picture[box.top + row * dot + y][box.left + col * dot + x];
                if (drawn != said) wrong.add('$row,$col: $drawn');
              }
            }
          }
        }
        expect(wrong.take(5), isEmpty);
      },
    );
  }

  testWidgets(
    'no seam shows between two dots where it lies between two pixels',
    (tester) async {
      await pumpKit(tester, _page(ratio: 2, at: const Offset(10.2, 10.3)));
      final picture = await _picture(tester, 2);
      final box = _darkBox(picture, corner: 50);
      final grid = QrImage(QrCode(payload: QrPayload.fromString(_address)));
      final dot = ((box.right - box.left) / grid.moduleCount).round();
      // The top and the left side of the first corner sign: seven dots in a
      // row, away from their outer edges.
      for (var i = 2; i < 7 * dot - 2; i++) {
        expect(picture[box.top + dot ~/ 2][box.left + i], lessThan(8));
        expect(picture[box.top + i][box.left + dot ~/ 2], lessThan(8));
      }
    },
  );

  testWidgets('another text is drawn as another code', (tester) async {
    await pumpKit(tester, _page());
    final first = await _picture(tester, 1);
    await pumpKit(tester, _page(data: 'https://example.com/pin/ANOTHER'));
    expect(await _picture(tester, 1), isNot(first));
    await pumpKit(tester, _page());
    expect(await _picture(tester, 1), first);
  });

  testWidgets('right to left it is the same picture, and not its mirror', (
    tester,
  ) async {
    await pumpKit(tester, _page());
    final first = await _picture(tester, 1);
    await pumpKit(tester, _page(), direction: TextDirection.rtl);
    expect(await _picture(tester, 1), first);
  });

  testWidgets('it is a picture with a name, no button and no stop', (
    tester,
  ) async {
    await withSemantics(tester, () async {
      await pumpKit(tester, _page(), preset: FormFactorPreset.tv);
      expect(
        tester.getSemantics(find.byType(NfQrCode)),
        isSemantics(
          label: _name,
          isImage: true,
          isButton: false,
          isFocusable: false,
          hasTapAction: false,
        ),
      );
      expect(nodesWhere(tester, (label) => label.contains('example')), 0);
      await press(tester, 'D');
      expect(focusedStopId(), isNull);
    });
  });

  test('it holds what makes dots that can be told apart, counted in bytes', () {
    expect(NfQrCode.canHold(_address), isTrue);
    expect(NfQrCode.canHold('a' * 213), isTrue);
    expect(NfQrCode.canHold('a' * 214), isFalse);
    expect(NfQrCode.canHold('ж' * 107), isFalse);
    final grid = QrImage(QrCode(payload: QrPayload.fromString('a' * 213)));
    expect(grid.moduleCount, 57);
  });

  kitGolden(
    'nf_qr_code',
    () => const NfQrCode(data: _address, size: 200, semanticLabel: _name),
  );
}
