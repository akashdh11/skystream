import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

void main() {
  test(
    'the nightfall barrel resolves from the workspace',
    () => expect(NightfallPackage.name, 'nightfall'),
  );
}
