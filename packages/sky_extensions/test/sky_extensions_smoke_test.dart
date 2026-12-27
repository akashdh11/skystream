import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test(
    'the sky_extensions barrel resolves from the workspace',
    () => expect(SkyExtensionsPackage.name, 'sky_extensions'),
  );
}
