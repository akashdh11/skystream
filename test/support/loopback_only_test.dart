// The loopback guard's wrapper (plan 3A, Task 3A-8's fix round; Ruling
// 3A-50): holdSocketsToLoopback, which holds a test's sockets to the loopback
// interface for the rest of the test, and puts back what it found. The guard
// it installs, sky_test's LoopbackOnly, has its own tests there (the final
// fix wave, item 23).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'loopback_only.dart';

void main() {
  test('holdSocketsToLoopback lifts a mocked HttpClient and installs a guard '
      'for the rest of the test', () {
    // As flutter_test's binding does once it is up; put back last.
    final before = HttpOverrides.current;
    addTearDown(() => HttpOverrides.global = before);
    HttpOverrides.global = _Mocked();
    final guard = holdSocketsToLoopback();
    expect(HttpOverrides.current, isNull);
    expect(IOOverrides.current, same(guard));
  });

  // Plan 3A's final fix wave (item 21; 3A-8's re-review, Minor 2): the
  // guard's own tear-down puts back what it found, so a later test in the
  // file meets flutter_test's mock again, not the real network.
  test("holdSocketsToLoopback's tear-down puts back the mocked HttpClient and "
      'the IOOverrides it found', () {
    final httpBefore = HttpOverrides.current;
    final ioBefore = IOOverrides.current;
    final mocked = _Mocked();
    final previous = _Previous();
    // Registered before the guard's, so it runs after it: tear-downs run
    // last first.
    addTearDown(() {
      final http = HttpOverrides.current;
      final io = IOOverrides.current;
      HttpOverrides.global = httpBefore;
      IOOverrides.global = ioBefore;
      expect(http, same(mocked), reason: 'the mocked HttpClient is back');
      expect(io, same(previous), reason: 'the IOOverrides it found are back');
    });
    HttpOverrides.global = mocked;
    IOOverrides.global = previous;
    final guard = holdSocketsToLoopback();
    expect(HttpOverrides.current, isNull);
    expect(IOOverrides.current, same(guard));
  });
}

/// A stand-in for flutter_test's mocked `HttpClient`.
final class _Mocked extends HttpOverrides {}

/// `IOOverrides` a test had in place before the guard.
final class _Previous extends IOOverrides {}
