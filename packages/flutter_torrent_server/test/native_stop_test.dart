import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// What iOS's stop must do and in which order (NP-05 Task 19), pinned as
/// source: no test here builds the Swift. The Kotlin has tests of its own
/// (`android/src/test`).
void main() {
  /// The plugin's code without its comments: what one says proves nothing.
  final swift = File('ios/Classes/FlutterTorrentServerPlugin.swift')
      .readAsStringSync()
      .replaceAll(RegExp(r'(?<=^|\s)//.*$', multiLine: true), '');

  /// The first block after [opener] in [code], braces included.
  String blockAfter(Pattern opener, String code) {
    final at = opener.allMatches(code).firstOrNull;
    if (at == null) fail('no $opener');
    final start = code.indexOf('{', at.end - 1);
    var depth = 0;
    for (var i = start; i < code.length; i++) {
      if (code[i] == '{') depth++;
      if (code[i] == '}' && --depth == 0) return code.substring(start, i + 1);
    }
    fail('$opener has no end');
  }

  /// The function that answers the method call [name].
  String handlerOf(String name) {
    final called = RegExp(
      'case "$name":\\s*(\\w+)\\(result: result\\)',
    ).firstMatch(swift);
    if (called == null) fail('$name is answered on the spot');
    return blockAfter('func ${called[1]}(', swift);
  }

  final onQueue = RegExp(r'\bstartQueue\.async \{');

  test("iOS's stop stops Go's server and forgets its port before it "
      'answers', () {
    final stop = blockAfter(onQueue, handlerOf('stop'));
    final forgets = stop.indexOf('serverPort = 0');
    final stops = stop.indexOf('TorrServerStopTorrentServer()');
    final answers = stop.indexOf('DispatchQueue.main.async');
    expect(forgets, isNonNegative);
    expect(stops, isNonNegative);
    expect(answers, greaterThan(forgets));
    expect(answers, greaterThan(stops));
  });

  test('its starts and stops share one queue, which runs one at a time, and '
      'nothing waits for it on the main thread', () {
    expect(
      blockAfter(onQueue, handlerOf('start')),
      contains('TorrServerStartTorrentServer('),
    );
    // Each call into Go for TorrServer is in one place: on that queue.
    for (final call in const [
      'TorrServerStartTorrentServer(',
      'TorrServerStopTorrentServer(',
    ]) {
      expect(call.allMatches(swift), hasLength(1), reason: call);
    }
    final queue = RegExp(r'startQueue = DispatchQueue\((.*)\)\n');
    expect(queue.firstMatch(swift)?[1], isNot(contains('concurrent')));
    expect(queue.hasMatch(swift), isTrue);
    expect(swift, isNot(contains('.sync')));
    expect(swift, isNot(contains('.wait(')));
  });

  test('it answers after 10 s though Go has not, and once', () {
    final stop = handlerOf('stop');
    expect(
      stop.replaceFirst(blockAfter(onQueue, stop), ''),
      contains('asyncAfter(deadline: .now() + 10'),
    );
    // One answer for both ways, behind one flag.
    expect('result('.allMatches(stop), hasLength(1));
  });

  test('a status is given up after 5 s; only an add may take minutes', () {
    expect(
      blockAfter('func getTorrentStatus(', swift),
      contains('timeoutInterval = 5\n'),
    );
  });

  test('four adds that wait leave room for the statuses', () {
    // The shared session has four connections to a host.
    expect(swift, isNot(contains('URLSession.shared')));
    expect(swift, contains('httpMaximumConnectionsPerHost = 16'));
  });
}
