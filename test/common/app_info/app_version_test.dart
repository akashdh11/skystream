import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:skystream/common/app_info/app_version.dart' show readAppVersion;

void main() {
  for (final (build, shown, what) in [
    ('42', '2.9.0 +42', 'a number of its own'),
    ('', '2.9.0', 'no number, as Windows and Linux say it'),
    ('2.9.0', '2.9.0', "no number, as Apple's systems say it"),
  ]) {
    test('a build with $what is shown as $shown', () async {
      PackageInfo.setMockInitialValues(
        appName: 'SkyStream',
        packageName: 'dev.akash.skystream',
        version: '2.9.0',
        buildNumber: build,
        buildSignature: '',
      );
      expect(await readAppVersion(), shown);
    });
  }
}
