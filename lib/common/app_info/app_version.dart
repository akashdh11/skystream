import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_version.g.dart';

/// The app's version for providers kept alive for the app's lifetime, such as
/// the CloudStream repository, which records the version a plugin failed to
/// load under.
///
/// A provider that is disposed when nothing watches it can be disposed under a
/// kept-alive provider that reads it while the read is still pending
/// (riverpod_lint's `only_use_keep_alive_inside_keep_alive`). This one is kept
/// alive too.
@Riverpod(keepAlive: true)
Future<String> keptAppVersion(Ref ref) => readAppVersion();

/// The version and the build's number, as Settings shows them: `2.9.0 +42`.
///
/// Only the version where the build was given no number (`version:` in the
/// pubspec without a `+`): Windows and Linux then say nothing for it, and Apple's
/// systems the version once more.
Future<String> readAppVersion() async {
  final PackageInfo(:version, :buildNumber) = await PackageInfo.fromPlatform();
  return buildNumber.isEmpty || buildNumber == version
      ? version
      : '$version +$buildNumber';
}
