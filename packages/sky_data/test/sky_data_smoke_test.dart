import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

void main() {
  test(
    'the sky_data barrel resolves from the workspace',
    () => expect(SkyDataPackage.name, 'sky_data'),
  );
}
