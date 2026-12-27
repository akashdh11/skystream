import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show loadNfFonts;
import 'package:sky_test/goldens.dart' show useNearGoldenComparator;

/// What `flutter test` runs around every test file in this package, before the
/// file's own `main`: it compares goldens as the app's tests do
/// ([useNearGoldenComparator]), and loads the fonts the kit draws with, so a
/// widget test and a golden typeset text and icons as the app does, not in the
/// blocks of Ahem, which the test engine uses for a font that is not loaded.
///
/// - Instrument Sans, the Nightfall family, from the package's own assets.
/// - Material Icons, which `NfIcons` draws, from the Flutter SDK. The package
///   does not declare `uses-material-design`: in a dependency that flag prints
///   an error-level line in every dependent's test run (1C Ruling 31), and an
///   app bundles the font with its own flag.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useNearGoldenComparator();
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadNfFonts(assetPrefix: '');
  await _loadMaterialIcons();
  await testMain();
}

Future<void> _loadMaterialIcons() async {
  final file = findMaterialIconsFont();
  if (file == null) {
    throw StateError(
      'MaterialIcons-Regular.otf is in neither place a Flutter SDK keeps it: '
      'bin/cache/artifacts/material_fonts/ under FLUTTER_ROOT '
      '(${Platform.environment['FLUTTER_ROOT']}) or under the SDK of the test '
      'runner (${Platform.resolvedExecutable}). Without it every icon in a '
      'kit test, and in a golden, is a block.',
    );
  }
  final bytes = await file.readAsBytes();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

/// The `MaterialIcons-Regular.otf` of the Flutter SDK that runs the tests, or
/// null when neither place has it.
///
/// The SDK keeps it in `bin/cache/artifacts/material_fonts/`. It is found under
/// `FLUTTER_ROOT`, which the `flutter` script sets and `flutter test` hands to
/// the test process, else beside the test runner, which is
/// `bin/cache/artifacts/engine/<platform>/flutter_tester` of the same SDK.
/// [environment] and [executable] stand in for the process's own, for a test.
File? findMaterialIconsFont({
  Map<String, String>? environment,
  String? executable,
}) {
  const font = 'MaterialIcons-Regular.otf';
  final root = (environment ?? Platform.environment)['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) {
    final file = File.fromUri(
      Directory(root).uri.resolve('bin/cache/artifacts/material_fonts/$font'),
    );
    if (file.existsSync()) return file;
  }
  // The font is in `artifacts/`, which is some folders above the runner.
  var folder = File(executable ?? Platform.resolvedExecutable).parent;
  while (true) {
    final file = File.fromUri(folder.uri.resolve('material_fonts/$font'));
    if (file.existsSync()) return file;
    final parent = folder.parent;
    if (parent.path == folder.path) return null;
    folder = parent;
  }
}
