/// On an Android TV the app lays out at 960 dp wide whatever density the box reports (1D-13).
///
/// ```
/// flutter test integration_test/device/tv_density_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-uninstall
/// ```
/// Prints one `DENSITY {json}` line.
// The printed line is the test's report.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('a television lays out at 960 dp', (tester) async {
    final view = tester.view;
    final width = view.physicalSize.longestSide / view.devicePixelRatio;
    final info = await DeviceInfoPlugin().androidInfo;
    final tv =
        info.systemFeatures.contains('android.software.leanback') ||
        info.systemFeatures.contains('android.hardware.type.television');
    print(
      'DENSITY ${jsonEncode({'tv': tv, 'physical': '${view.physicalSize}', 'ratio': view.devicePixelRatio, 'widthDp': width})}',
    );
    if (tv) expect(width, inInclusiveRange(952, 968));
  }, skip: !Platform.isAndroid);
}
