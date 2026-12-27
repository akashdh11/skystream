/// The running build's data lives under its own channel's identity.
///
/// A preview build must never read or write the production app's data. On
/// Android, iOS and macOS the flavor gives each channel its own application or
/// bundle ID, and the ID names the data. On Windows and Linux the folder comes
/// from the native identity that CMake sets from `SKYSTREAM_CHANNEL`, or else
/// the flavor: the exe's `ProductName` and the GTK application ID.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sky_core/sky_core.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('the build lives under its channel identity', (tester) async {
    final channel = AppChannel.current;
    if (Platform.isWindows || Platform.isLinux) {
      final dir = await getApplicationSupportDirectory();
      expect(
        p.basename(dir.path),
        channel.supportDirectoryName(Platform.operatingSystem),
        reason:
            'a ${channel.name} build must keep its data under its own folder, '
            'not ${dir.path}',
      );
      // On Linux the cache folder falls back to the binary's name the same way.
      if (Platform.isLinux) {
        final cache = await getApplicationCacheDirectory();
        expect(
          p.basename(cache.path),
          channel.applicationId,
          reason:
              'a ${channel.name} build must keep its cache under its own '
              'folder, not ${cache.path}',
        );
      }
    } else {
      expect(
        (await PackageInfo.fromPlatform()).packageName,
        channel.applicationId,
      );
    }
  });
}
