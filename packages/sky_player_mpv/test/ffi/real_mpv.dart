import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/ffi_mpv_client.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';

/// The path of the libmpv to test with. Empty if there is none.
final realLibmpv = Platform.environment['SKY_MPV_LIBRARY'] ?? '';

/// Why the tests that need a real libmpv are skipped, or false.
final Object skipWithoutLibmpv = realLibmpv.isEmpty
    ? 'Set SKY_MPV_LIBRARY to the path of a libmpv, 0.42 or newer.'
    : false;

/// A film that mpv makes itself.
String film({int seconds = 3600}) =>
    'av://lavfi:testsrc2=duration=$seconds:rate=25:size=64x36';

/// One with two pictures to choose from.
const twoPictures =
    'av://lavfi:testsrc2=rate=25:size=64x36[out0];'
    'testsrc=rate=25:size=64x36[out1]';

/// Starts a real mpv that shows and plays nothing. It ends with the test.
Future<FfiMpvClient> startMpv([Map<String, String> options = const {}]) async {
  final plan = planLibmpv(const MpvEngineConfig(), MpvHostInfo.current());
  final client = await FfiMpvClient.start(
    MpvLibraryPlan(
      // No other one, or a wrong path would go unnoticed.
      candidates: [realLibmpv],
      platformOptions: plan.platformOptions,
      lcNumeric: plan.lcNumeric,
      missingText: plan.missingText,
      tooOldText: plan.tooOldText,
    ),
    options: {
      'config': 'no',
      'idle': 'yes',
      'vo': 'null',
      'ao': 'null',
      ...options,
    },
    logLevel: 'warn',
  );
  addTearDown(client.destroy);
  return client;
}

/// The newest value of each of [properties], as the engine would know it.
Map<String, Object?> watch(MpvClient client, List<String> properties) {
  final told = <String, Object?>{};
  client.events.listen((event) {
    if (event case MpvPropertyChange(:final name, :final value)) {
      told[name] = value;
    }
  });
  properties.forEach(client.observeProperty);
  return told;
}

/// Loads [film] and waits until it plays.
Future<void> play(MpvClient client, [String? address]) async {
  final playing = client.events.firstWhere((e) => e is MpvPlaybackRestart);
  await client.command(['loadfile', address ?? film()]);
  await playing;
}

/// Waits until [condition] holds, however busy the computer is.
Future<void> waitUntil(
  String what,
  FutureOr<bool> Function() condition, {
  int seconds = 30,
}) async {
  final clock = Stopwatch()..start();
  while (!await condition()) {
    if (clock.elapsed.inSeconds >= seconds) {
      fail('Still not after $seconds s: $what');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// How many threads this process has now.
int countThreads() => Platform.isLinux
    ? Directory('/proc/self/task').listSync().length
    // macOS. Each thread has a line of its own, below a title.
    : LineSplitter.split(Process.runSync('ps', ['-M', '$pid']).stdout as String)
              .length -
          1;

/// A web server on this computer that takes its time. While mpv loads something
/// from it on its own thread, it answers nobody.
final class SlowServer {
  SlowServer._(this._server) {
    _server.listen((request) {
      _requests.add(request);
      if (!_asked.isCompleted) _asked.complete();
    });
  }

  static Future<SlowServer> start() async {
    final server = SlowServer._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => server._server.close(force: true));
    return server;
  }

  final HttpServer _server;
  final _requests = <HttpRequest>[];
  final _asked = Completer<void>();

  /// An address with an empty file behind it.
  String get address => 'http://127.0.0.1:${_server.port}/empty.conf';

  /// mpv has asked for the file, and waits now.
  Future<void> get asked => _asked.future;

  Future<void> answer() async {
    for (final request in _requests) {
      request.response.write('\n');
      await request.response.close();
    }
  }
}
