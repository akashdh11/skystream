// What the tests on a device share: how they start, the origin that serves their
// media, and an engine with everything it says.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Call it first in `main`.
void startDeviceTests() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // The simulator turns semantics on at a moment of its own, and the test that
  // runs then would fail. So they are on from the start.
  binding.platformDispatcher.semanticsEnabledTestValue = true;
  // The app draws by itself, as it does outside of a test.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
}

/// Waits until [isTrue]. After [limit] the test fails, with [what] and with what
/// [seen] says.
Future<void> waitUntil(
  String what,
  FutureOr<bool> Function() isTrue, {
  Duration limit = const Duration(seconds: 30),
  String Function()? seen,
}) async {
  final waiting = Stopwatch()..start();
  while (!await isTrue()) {
    if (waiting.elapsed > limit) {
      final last = seen == null ? '' : ' Last seen: ${seen()}';
      fail('Waited ${limit.inSeconds} seconds until $what.$last');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// One line of the origin's log. Of the headers it holds these two only, and
/// `Origin.tell('require', …)` checks any other.
typedef OriginRequest = ({
  String method,
  String path,
  int? status,

  /// `bytes=0-1023`, or nothing.
  String range,
  String? userAgent,
  List<String> cookieNames,

  /// Why it was refused, such as `status` or `require:X-Name`.
  String? why,
});

/// The test origin as one test uses it: `tool/qoe/server.py`, started from the
/// repository's root.
///
///   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
///
/// The test needs `--dart-define=QOE_PORT=$QOE_PORT`, and for an iPhone
/// `QOE_HOST` with this Mac's address too.
final class Origin {
  Origin._(this._name, this._since);

  static const _host = String.fromEnvironment(
    'QOE_HOST',
    defaultValue: '127.0.0.1',
  );
  static const _port = int.fromEnvironment('QOE_PORT');

  final String _name;

  /// When it was reset, by the origin's own clock.
  final int _since;

  /// An origin that does nothing unusual, and has forgotten what an earlier test
  /// asked of it. [name] is the test's own, one word: an address with it in is
  /// in nobody's cache.
  static Future<Origin> start(String name) async {
    if (_port == 0) fail('Give the test --dart-define=QOE_PORT=…');
    final answer = await _control('reset') as Map<String, Object?>;
    return Origin._(name, answer['epochMs']! as int);
  }

  /// The address of [path], a file below `tool/qoe/media`.
  Uri media(String path) => Uri.http('$_host:$_port', '/r/$_name/$path');

  /// One of the origin's controls, as the top of `server.py` lists them:
  /// `tell('status', {'code': 503, 'secs': 10})`.
  Future<void> tell(
    String command, [
    Map<String, Object> query = const {},
  ]) async {
    if (_controls[command] case final names?
        when !setEquals(names, query.keys.toSet()..remove('retryAfter'))) {
      fail('$command takes ${names.join(', ')}, not ${query.keys.join(', ')}');
    }
    await _control(command, query);
  }

  /// What each control has to be told. The origin is silent about a slip in a
  /// name: a `rate` without `kbps` would mean no limit.
  static const _controls = {
    'stall': {'secs'},
    'drop': {'secs'},
    'rate': {'kbps'},
    'schedule': {'steps'},
    'status': {'code', 'secs'},
    'require': {'header', 'value'},
    'cookie': {'name', 'value'},
    'live': {'kind', 'secs'},
  };

  /// What was asked of it since [start], the oldest first. It drops the test's
  /// name from each path, so only the time tells one test's requests from
  /// another's.
  Future<List<OriginRequest>> requests() async {
    final log = await _control('requests', {'since': _since}) as List<Object?>;
    return [
      for (final line in log.cast<Map<String, Object?>>())
        (
          method: line['method']! as String,
          path: line['path']! as String,
          status: line['status'] as int?,
          range: line['range'] as String? ?? '',
          userAgent: line['ua'] as String?,
          cookieNames: [...?(line['cookies'] as List<Object?>?)?.cast()],
          why: line['why'] as String?,
        ),
    ];
  }

  static Future<Object?> _control(
    String command, [
    Map<String, Object> query = const {},
  ]) async {
    final client = HttpClient();
    try {
      final uri = Uri.http('$_host:$_port', '/_control/$command', {
        for (final MapEntry(:key, :value) in query.entries) key: '$value',
      });
      final response = await (await client.getUrl(uri)).close();
      final answer = jsonDecode(await utf8.decodeStream(response));
      if (answer case {'ok': false, 'why': final why}) {
        fail('The origin refused $command: $why');
      }
      return answer;
    } finally {
      client.close(force: true);
    }
  }
}

/// Room for a long film on any device.
const deviceBudget = BufferBudget(
  maxBytes: 64 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 60),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 60),
  diskCacheBytes: 512 << 20,
);

/// Somebody may be working at this Mac, and the simulators play through it too.
const _hasSound = bool.fromEnvironment('SOUND');

/// One engine, and everything it has said. It is disposed when the test is over.
final class Rig {
  Rig([PlayerEngine? engine]) : engine = engine ?? SkyPlayerPlatform.create() {
    if (!_hasSound) unawaited(this.engine.setVolume(0));
    this.engine.snapshots.listen(heard.add);
    this.engine.events.listen(heard.add);
    addTearDown(dispose);
  }

  final PlayerEngine engine;

  /// Its snapshots and events, in the order they came.
  final heard = <Object>[];

  Iterable<PlayerSnapshot> get snapshots => heard.whereType();
  Iterable<Failed> get failures => heard.whereType();

  PlayerSnapshot get now => engine.current;

  bool _isDisposed = false;

  /// Puts the engine's picture on the whole screen.
  Future<void> show(WidgetTester tester) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox.expand(child: Builder(builder: engine.buildSurface)),
    ),
  );

  Future<void> open(
    PlaybackSource source, {
    Duration? start,
    bool autoPlay = true,
  }) => engine.open(
    source,
    start: start,
    autoPlay: autoPlay,
    budget: deviceBudget,
  );

  /// As [waitUntil], and a failure tells how the engine stands.
  Future<void> until(
    String what,
    bool Function() isTrue, {
    Duration limit = const Duration(seconds: 30),
  }) => waitUntil(what, isTrue, limit: limit, seen: _describe);

  /// The engine has given up, and said why. The two come one after the other.
  Future<void> untilFailed({Duration limit = const Duration(seconds: 30)}) =>
      until(
        'it has failed',
        () =>
            now.state == PlaybackState.failed &&
            failures.any((it) => !it.recoverable),
        limit: limit,
      );

  /// Seeks, and waits until playback stands within a second of [target] again.
  /// Dart shows the target from the call on, so the place alone says nothing.
  Future<void> seekAndLand(
    Duration target, {
    SeekMode mode = SeekMode.exact,
  }) async {
    await engine.seekTo(target, mode: mode);
    await until(
      'the seek to $target has landed',
      () =>
          now.state == PlaybackState.ready &&
          (now.clock.now - target).abs() <= const Duration(seconds: 1),
    );
  }

  String _describe() =>
      '${now.state.name} at ${now.clock.now} of ${now.duration}, '
      'route "${now.route}", failures: ${failures.toList()}';

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await engine.dispose();
  }
}
