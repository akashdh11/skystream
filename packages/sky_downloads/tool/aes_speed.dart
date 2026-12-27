import 'dart:io';
import 'dart:typed_data';

import 'package:sky_downloads/src/hls/unlock.dart';

/// How fast a part is unlocked. Compiled, since that is how the app runs.
void main() {
  final bytes = Uint8List(32 * 1024 * 1024);
  for (var i = 0; i < 3; i++) {
    final watch = Stopwatch()..start();
    unlock(bytes, key: Uint8List(16), start: Uint8List(16));
    stdout.writeln('${32000 ~/ watch.elapsedMilliseconds} MB a second');
  }
}
