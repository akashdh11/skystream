/// The golden pictures: where their tests run ([skipGoldens]), and how a
/// picture is compared with its master ([NearGoldenComparator]).
///
/// It is a library of its own beside `sky_test.dart`, which exports it, because
/// every test file of a package loads the package's `flutter_test_config.dart`:
/// that one needs this and nothing else of sky_test.
library;

import 'dart:ffi' show Abi;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Image;

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';

/// Whether golden tests are skipped on this machine ([goldensRunOn]).
///
/// Pass it to `testWidgets` as `skip: skipGoldens`, and put `golden:` in the
/// test's name: `tool/goldens.sh` runs the goldens by it.
final bool skipGoldens = !goldensRunOn(Abi.current());

/// Whether goldens are drawn and compared on [abi]: on ARM Linux alone.
///
/// What draws a picture and what compares it have to be the same platform.
/// macOS and Windows draw text their own way, and another processor may round a
/// gradient or a shadow differently. Our VM and CI's golden job are ARM Linux.
bool goldensRunOn(Abi abi) => abi == Abi.linuxArm64;

/// How far a channel of a pixel may be from its master's, of 255 steps.
///
/// One step is a rounding that went the other way, and two are that in each of
/// two layers. Nobody sees either. Three would hide a real mistake: the kit's
/// two closest solid colours, a card's surface and a sheet's, are 3 apart.
const int kGoldenSteps = 2;

/// Flutter's own comparator, except that a picture also passes when no channel
/// of any pixel is more than [kGoldenSteps] from its master's.
///
/// It forgives no share of the pixels, however small: that is what a missing
/// icon looks like.
class NearGoldenComparator extends LocalFileComparator {
  /// Compares the goldens of [testFile], whose folder their names start from.
  NearGoldenComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final exact = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    try {
      if (exact.passed) return true;
      // Flutter's words for two sizes, or for a file that holds no picture.
      var error = exact.error;
      if (exact.diffs
          case {'masterImage': final master, 'testImage': final test}
          when master.width == test.width && master.height == test.height) {
        final far = await _farPixels(master, test);
        if (far.count == 0) return true;
        final at = far.within;
        error =
            'Pixel test failed, ${far.count} of ${test.width * test.height} '
            'pixels differ by more than $kGoldenSteps steps of 255, by '
            '${far.most} at most, in the ${at.width} x ${at.height} rectangle '
            'at (${at.left}, ${at.top}).';
      }
      // Writes the images, all four of Flutter's own, and names their folder.
      final output = await generateFailureOutput(
        ComparisonResult(
          passed: false,
          diffPercent: exact.diffPercent,
          error: error,
          diffs: exact.diffs,
        ),
        golden,
        basedir,
      );
      throw FlutterError(output);
    } finally {
      exact.dispose();
    }
  }
}

/// The pixels of [test] with a channel more than [kGoldenSteps] from the same
/// pixel's in [master], a picture of the same size: how many they are, by how
/// many steps the farthest is off, and the rectangle they are within.
Future<({int count, int most, math.Rectangle<int> within})> _farPixels(
  Image master,
  Image test,
) async {
  final a = (await master.toByteData())!, b = (await test.toByteData())!;
  var count = 0, most = 0;
  var left = test.width, top = test.height, right = 0, bottom = 0;
  for (var pixel = 0; pixel < test.width * test.height; pixel++) {
    var steps = 0;
    for (var i = pixel * 4; i < pixel * 4 + 4; i++) {
      steps = math.max(steps, (a.getUint8(i) - b.getUint8(i)).abs());
    }
    if (steps <= kGoldenSteps) continue;
    final x = pixel % test.width, y = pixel ~/ test.width;
    count++;
    most = math.max(most, steps);
    left = math.min(left, x);
    top = math.min(top, y);
    right = math.max(right, x + 1);
    bottom = math.max(bottom, y + 1);
  }
  final within = math.Rectangle(left, top, right - left, bottom - top);
  return (count: count, most: most, within: within);
}

/// Compares the goldens of the test file about to run with a
/// [NearGoldenComparator]. A package's `flutter_test_config.dart` calls it.
///
/// It takes the place of Flutter's own comparator and of no other. A test that
/// sets one of its own does so after this, and keeps it. The tests in the
/// package's folder [except], and in the folders below it, keep Flutter's.
void useNearGoldenComparator({String? except}) {
  final current = goldenFileComparator;
  if (current is! LocalFileComparator) return;
  if (except != null && current.basedir.path.contains('/$except/')) return;
  // It takes the test file, of which it reads the folder alone.
  goldenFileComparator = NearGoldenComparator(current.basedir.resolve('_'));
}
