// Real sockets for a test, held to the loopback interface (plan 3A, Task
// 3A-8's fix round; Ruling 3A-50): the metadata clients' host tests reach
// servers on the loopback, and a wrong address must fail the test rather
// than reach a host. Task 3A-9's host tests use the same guard.
//
// The guard itself, LoopbackOnly, is sky_test's, which integration_test/ uses
// too (the final fix wave, item 23). This is the wrapper that knows
// flutter_test's binding.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show LoopbackOnly;

/// Real sockets for the rest of the current test, the loopback's alone.
///
/// flutter_test's binding answers every `HttpClient`'s request with a 400
/// once it is up, and opens no connection, so this lifts that
/// (`HttpOverrides.global = null`) and installs a [LoopbackOnly]. The test's
/// tear-down puts both back and fails the test when any host was refused.
/// Call it in a `setUp` or a test's body; it returns the guard.
LoopbackOnly holdSocketsToLoopback() {
  final http = HttpOverrides.current;
  final io = IOOverrides.current;
  final guard = LoopbackOnly();
  HttpOverrides.global = null;
  IOOverrides.global = guard;
  addTearDown(() {
    HttpOverrides.global = http;
    IOOverrides.global = io;
    expect(
      guard.refused,
      isEmpty,
      reason: 'a socket was asked off the loopback',
    );
  });
  return guard;
}
