import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

void main() {
  final flutter = Platform.environment['FLUTTER_ROOT'];

  // The codepoints an app has from `Icons` belong to this very file. A Flutter
  // with a newer one: copy it here, with its licence.
  test("the icon font is that of the Flutter which builds the app", () {
    final itsOwn = paths.join(flutter!, 'bin/cache/artifacts/material_fonts');
    for (final (here, there) in [
      ('MaterialIcons-Regular.otf', 'MaterialIcons-Regular.otf'),
      ('MaterialIcons-LICENSE.txt', 'MaterialIcons_LICENSE.txt'),
    ]) {
      expect(
        File('assets/osd_fonts/$here').readAsBytesSync(),
        File(paths.join(itsOwn, there)).readAsBytesSync(),
        reason: here,
      );
    }
  }, skip: flutter == null ? 'only `flutter test` says where it is' : false);
}
