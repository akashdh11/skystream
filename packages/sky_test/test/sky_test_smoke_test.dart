import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

void main() {
  test(
    'the sky_test barrel resolves from the workspace',
    () => expect(SkyTestPackage.name, 'sky_test'),
  );
}
