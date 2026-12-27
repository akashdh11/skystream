// The rig's own guard (plan 3I, Task 3I-3): holdToLoopback, which every suite
// over the rig asks for first. LoopbackOnly and LoopbackDirect, which it
// installs, have their own tests in sky_test.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show LoopbackDirect, LoopbackOnly;

import 'metadata_rig.dart';

void main() {
  test("holdToLoopback installs both guards for the case, and its tear-down "
      'puts back what it found', () {
    final io = IOOverrides.current;
    final http = HttpOverrides.current;
    final ioBefore = _Io();
    final httpBefore = _Http();
    // Registered before the guard's, so it runs after it.
    addTearDown(() {
      final (ioAfter, httpAfter) = (IOOverrides.current, HttpOverrides.current);
      IOOverrides.global = io;
      HttpOverrides.global = http;
      expect(ioAfter, same(ioBefore));
      expect(httpAfter, same(httpBefore));
    });
    IOOverrides.global = ioBefore;
    HttpOverrides.global = httpBefore;
    holdToLoopback();
    expect(IOOverrides.current, isA<LoopbackOnly>());
    // Given the guard, it holds the client's https too, which a socket's
    // override never sees.
    expect(
      HttpOverrides.current,
      isA<LoopbackDirect>().having(
        (direct) => direct.guard,
        'guard',
        same(IOOverrides.current),
      ),
    );
  });

  // A suite over the rig that never asks for it could reach a real host the
  // day its script misses one.
  test('every suite over the rig asks for it', () {
    final suites = [
      for (final file in Directory('test').listSync(recursive: true))
        if (file is File && file.path.endsWith('_test.dart'))
          if (file.readAsStringSync() case final source
              when source.contains("support/metadata_rig.dart'"))
            (file.path, source.contains('holdToLoopback')),
    ];
    expect(suites, hasLength(greaterThanOrEqualTo(9)));
    expect([
      for (final (path, asks) in suites)
        if (!asks) path,
    ], isEmpty);
  });
}

final class _Io extends IOOverrides {}

final class _Http extends HttpOverrides {}
