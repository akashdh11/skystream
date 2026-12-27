/// The oldest iOS and macOS the app runs on stand in many places, which have to
/// name the same one: a pod built for a newer system than the app's breaks the
/// app there, and one built for an older system hides calls that fail.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (platform, folder, setting, minimum) in const [
    ('ios', 'ios', 'IPHONEOS_DEPLOYMENT_TARGET', '18.0'),
    ('osx', 'macos', 'MACOSX_DEPLOYMENT_TARGET', '15.0'),
  ]) {
    test('$folder: the project and the Podfile name $minimum', () {
      final project = File('$folder/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      expect(
        {
          for (final target in RegExp(
            '$setting = ([^;]+);',
          ).allMatches(project))
            target[1],
        },
        {minimum},
      );
      expect(
        File('$folder/Podfile').readAsStringSync(),
        contains("\nplatform :$platform, '$minimum'\n"),
      );
    });
  }

  // Each build reads the one of its workspace. Where that isn't in git it takes
  // the newest of what AetherEngine brings along, and iPhone and Mac may differ.
  test('iPhone and Mac are built with the same Swift packages', () {
    final files = [
      for (final folder in const ['ios', 'macos'])
        for (final place in const [
          'Runner.xcworkspace',
          'Runner.xcodeproj/project.xcworkspace',
        ])
          '$folder/$place/xcshareddata/swiftpm/Package.resolved',
    ];
    final git = Process.runSync('git', ['ls-files', '--', ...files]);
    expect((git.stdout as String).trim().split('\n')..sort(), files..sort());
    expect({
      for (final file in files) File(file).readAsStringSync(),
    }, hasLength(1));
  });
}
