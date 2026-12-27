/// The app's icons on macOS, Windows and Linux, which nobody there cuts to a
/// shape: `swift tool/app_icons.swift` makes them with macOS's round one.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// The width of a picture, once its height is the same, its middle is covered
/// and its corners are clear.
Future<int> _sizeOfRound(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final pixels = (await image.toByteData())!;
  final side = image.width;
  expect(image.height, side);
  int alpha(int x, int y) => pixels.getUint8((y * side + x) * 4 + 3);
  expect([
    alpha(0, 0),
    alpha(side - 1, 0),
    alpha(0, side - 1),
    alpha(side - 1, side - 1),
  ], everyElement(0));
  expect(alpha(side ~/ 2, side ~/ 2), 255);
  image.dispose();
  codec.dispose();
  return side;
}

Future<int> _sizeOf(String path) => _sizeOfRound(File(path).readAsBytesSync());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("Windows' one has each size that Windows asks for", () async {
    final ico = File('windows/runner/resources/app_icon.ico').readAsBytesSync();
    final data = ByteData.sublistView(ico);
    final sizes = <int>[];
    for (var entry = 0; entry < data.getUint16(4, Endian.little); entry++) {
      final at = 6 + 16 * entry;
      final length = data.getUint32(at + 8, Endian.little);
      final start = data.getUint32(at + 12, Endian.little);
      final side = await _sizeOfRound(
        Uint8List.sublistView(ico, start, start + length),
      );
      // One byte, in which 0 is 256.
      expect([ico[at], ico[at + 1]], everyElement(side % 256));
      sizes.add(side);
    }
    expect(sizes, [16, 20, 24, 32, 40, 48, 64, 128, 256]);
  });

  test("the AppImage's lie in the folder of their size", () async {
    final script = File('scripts/build_appimage.sh').readAsStringSync();
    expect(script, contains(r'icons="$root/linux/packaging/icons"'));
    expect(
      script,
      contains(r'"$icons/$size.png" "$appdir/usr/share/icons/hicolor/'),
    );
    final sizes = RegExp(r'for size in ([\d ]+); do')
        .firstMatch(script)!
        .group(1)!
        .split(' ')
        .map(int.parse);
    expect(sizes, containsAll([48, 256]));
    for (final size in sizes) {
      expect(await _sizeOf('linux/packaging/icons/$size.png'), size);
    }
  });

  test("the .deb's has the size of the larger folder it lands in", () async {
    final icon = RegExp(r'^icon: (\S+)$', multiLine: true).firstMatch(
      File('linux/packaging/deb/make_config.yaml').readAsStringSync(),
    );
    expect(await _sizeOf(icon!.group(1)!), 256);
  });

  test('the Linux program finds those for its windows beside it', () {
    final placed = RegExp(r'foreach\(size ([\d ]+)\)')
        .firstMatch(File('linux/CMakeLists.txt').readAsStringSync())!
        .group(1)!
        .split(' ');
    final read = RegExp(r'"(\d+)\.png"')
        .allMatches(File('linux/runner/my_application.cc').readAsStringSync())
        .map((match) => match.group(1));
    expect(read, placed);
    for (final size in placed) {
      expect(File('linux/packaging/icons/$size.png').existsSync(), isTrue);
    }
  });

  test("macOS' have the size of their name", () async {
    const set = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
    for (final size in [16, 32, 64, 128, 256, 512, 1024]) {
      expect(await _sizeOf('$set/app_icon_$size.png'), size);
    }
  });
}
