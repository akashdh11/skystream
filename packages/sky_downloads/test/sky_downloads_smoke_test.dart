import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

void main() {
  test(
    'the sky_downloads barrel resolves from the workspace',
    () => expect(SkyDownloadsPackage.name, 'sky_downloads'),
  );
}
