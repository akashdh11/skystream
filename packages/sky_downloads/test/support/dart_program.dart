import 'dart:io';

import 'package:path/path.dart' as p;

/// The program that runs a Dart file: this one, or the SDK's own under
/// `flutter test`, whose program can't.
final String dartProgram = switch (Platform.environment['FLUTTER_ROOT']) {
  final root?
      when p.basenameWithoutExtension(Platform.resolvedExecutable) ==
          'flutter_tester' =>
    p.join(
      root,
      'bin',
      'cache',
      'dart-sdk',
      'bin',
      Platform.isWindows ? 'dart.exe' : 'dart',
    ),
  _ => Platform.resolvedExecutable,
};
