import 'dart:async';
import 'dart:io' show File, IOOverrides;
import 'dart:typed_data' show ByteData;

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:sky_test/goldens.dart' show useNearGoldenComparator;
import 'package:sky_test/loopback.dart' show LoopbackOnly;
import 'package:skystream/common/l10n/app_texts.dart' show debugReadTexts;
import 'package:skystream/common/net/offline_probe.dart' show debugConnectivity;
import 'package:skystream/common/net/sign_in_source.dart'
    show NoSignIn, debugSignInSource;

/// What `flutter test` runs around every test file of the app, before the
/// file's own `main`: it compares goldens with a comparator that forgives a
/// colour step or two ([useNearGoldenComparator]), and gives every test a
/// device on Wi-Fi ([debugConnectivity]), whose own plugin never answers here,
/// and which wants no sign-in ([debugSignInSource]).
///
/// The app's languages come from the disk, each at once ([debugReadTexts]), so
/// no test waits for one.
///
/// The player's pictures are drawn for review by eye (tag `golden`), so its
/// tests keep Flutter's own comparator.
///
/// And no plain socket leaves this machine. flutter_test keeps an `HttpClient`
/// off the internet, but DNS over HTTPS connects by itself (plan 6B, Task
/// 6B-5b): without this, a test that switches it on would ask the real service.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useNearGoldenComparator(except: 'test/features/player');
  debugConnectivity = () async => const [ConnectivityResult.wifi];
  debugSignInSource = const NoSignIn();
  debugReadTexts = (key) => ByteData.sublistView(File(key).readAsBytesSync());
  IOOverrides.global = LoopbackOnly();
  await testMain();
}
