import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'the sky_core barrel resolves from the workspace',
    () => expect(SkyCorePackage.name, 'sky_core'),
  );
}
