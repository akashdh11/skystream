import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';

const _rounds = 50;

/// In which order Dart hears what the native side says and what it answers. The
/// port's Dart half rests on that, and only a device can tell.
///
/// The native side is played by the two probes in `BridgeProbe.kt`, but for the
/// last test.
void main() {
  useDevice();
  for (final busy in [false, true]) {
    group(busy ? 'busy:' : 'idle:', () {
      _rawBridge(busy);
      _throughTheEngine(busy);
      _realPlugin(busy);
    });
  }
}

/// What holds here is what a native engine may count on. It may not count on
/// the order of an answer and what comes from the main thread's queue: mostly
/// the answer is first, but not always.
void _rawBridge(bool busy) {
  testWidgets('the raw bridge', (tester) async {
    if (busy) await _overload(tester);
    final host = SkyPlayerHostApi(messageChannelSuffix: 'moments');
    final ear = _Ear();
    SkyPlayerEventApi.setUp(ear, messageChannelSuffix: 'moments');
    final id = await host.create();

    Future<void> open(int call) => host.open(id, _request(call));
    Future<void> seekTo(int call) => host.seekTo(id, call, 0, false);
    Future<void> addSubtitle(int call) =>
        host.addSubtitle(id, SubtitleMessage(uri: '$call', headers: {}));

    /// Makes [calls] in one go. Answers what was heard, in order.
    Future<List<String>> round(
      List<Future<void> Function(int call)> calls, {
      required int messages,
    }) async {
      ear.heard.clear();
      for (final (index, call) in calls.indexed) {
        unawaited(() async {
          await call(index + 1);
          ear.heard.add('answer ${index + 1}');
        }());
      }
      await waitUntil(
        () => ear.heard.length == messages + calls.length,
        orSay: () => 'only heard ${ear.heard}',
      );
      return [...ear.heard];
    }

    await _repeat('open', () => round([open], messages: 2), [
      ['inside 1', 'answer 1'],
      ['inside 1', 'posted 1'],
    ]);
    await _repeat('seekTo', () => round([seekTo], messages: 2), [
      ['inside 1', 'answer 1'],
      ['inside 1', 'posted 1'],
    ]);
    // Even what is said after the answer is given comes before it.
    await _repeat('addSubtitle', () => round([addSubtitle], messages: 3), [
      ['inside 1', 'after 1', 'answer 1'],
    ]);
    await _repeat(
      'open and two seeks in one go',
      () => round([open, seekTo, seekTo], messages: 6),
      [
        for (final call in [1, 2, 3]) ['inside $call', 'answer $call'],
        for (final what in ['inside', 'answer', 'posted'])
          ['$what 1', '$what 2', '$what 3'],
      ],
    );
    await _repeat(
      'ten messages in a row over both channels',
      () => round([(_) => host.stop(id)], messages: 10),
      [
        [for (var turn = 1; turn <= 10; turn++) '$turn', 'answer 1'],
      ],
    );
    // So nobody knows the player yet when it speaks inside `create`.
    await _repeat(
      'create',
      () async {
        late int made;
        final heard = await round([
          (_) async => made = await host.create(),
        ], messages: 1);
        await host.dispose(made);
        return heard;
      },
      [
        ['inside 0', 'answer 1'],
      ],
    );
    await host.dispose(id);
  });
}

void _throughTheEngine(bool busy) {
  testWidgets('rule 2: nothing of the old source after open', (tester) async {
    if (busy) await _overload(tester);
    final it = _Watched();
    var opened = 0;
    var late = 0;
    final wrong = <String>[];
    void check(String where, int? source) {
      if (source != null && source != opened) {
        wrong.add('$where shows $source, $opened is open');
      }
    }

    it.ear.onSnapshotOf = (source, _) {
      if (source != opened) late++;
      check('current', it.engine.current.videoHeight);
    };
    it.engine.snapshots.listen((it) => check('snapshots', it.videoHeight));
    it.engine.events.listen((it) {
      if (it is VideoSizeChanged) check('events', it.height);
    });

    void open() {
      opened++;
      unawaited(it.engine.open(_source(opened), budget: BufferBudget.test));
      check('current', it.engine.current.videoHeight);
    }

    for (var round = 0; round < _rounds; round++) {
      open();
      // Without a pause both go out in one go.
      if (round % 10 > 0) await _pause(round % 10);
      open();
      await waitUntil(
        () => it.engine.current.videoHeight == opened && it.isReady,
        orSay: () => 'source $opened never got ready: ${it.engine.current}',
      );
    }
    debugPrint('ORDER rule 2: $late late messages');
    expect(wrong, isEmpty);
    expect(late, isPositive, reason: 'nothing was late, so nothing was tested');
    await it.engine.dispose();
  });

  testWidgets('rule 4: a seek shows its target, and no earlier one after it', (
    tester,
  ) async {
    if (busy) await _overload(tester);
    final it = _Watched();
    unawaited(it.engine.open(_source(1), budget: BufferBudget.test));
    await it.untilReady();

    var target = Duration.zero;
    final targets = <Duration>{};
    var seeks = 0;
    var late = 0;
    // What the stream still held when the last seek was made: the targets of
    // the seeks before it, and where it played before them.
    var earlierTargets = 0;
    var oldPositions = 0;
    var isThere = false;
    final wrong = <String>[];
    bool fits(PlayerSnapshot snapshot) {
      final position = snapshot.clock.anchor;
      return position >= target &&
          position < target + const Duration(seconds: 60);
    }

    void checkCurrent() {
      if (!fits(it.engine.current)) {
        wrong.add(
          'current is at ${it.engine.current.clock.anchor}, not $target',
        );
      }
    }

    it.ear.onSnapshotOf = (_, seekId) {
      if (seekId != seeks) late++;
      checkCurrent();
    };
    it.engine.snapshots.listen((snapshot) {
      final position = snapshot.clock.anchor;
      if (position == target) isThere = true;
      if (isThere) {
        if (!fits(snapshot)) wrong.add('snapshots say $position, not $target');
      } else if (targets.contains(position)) {
        earlierTargets++;
      } else {
        oldPositions++;
      }
    });

    void seekTo(int seconds) {
      seeks++;
      isThere = false;
      targets.add(target = Duration(seconds: seconds));
      unawaited(it.engine.seekTo(target));
      checkCurrent();
    }

    for (var round = 0; round < _rounds; round++) {
      final from = round * 20;
      targets.clear();
      seekTo(from + 1500);
      if (round % 7 > 0) await _pause(round % 7);
      seekTo(from + 100);
      if (round % 5 > 0) await _pause(round % 5);
      seekTo(from + 700);
      await waitUntil(
        () => isThere && it.isReady,
        orSay: () => 'no seek to $target: ${it.engine.current}',
      );
    }
    debugPrint(
      'ORDER rule 4: $late late messages; the stream still held '
      '$earlierTargets earlier targets and $oldPositions old positions',
    );
    expect(wrong, isEmpty);
    expect(late, isPositive, reason: 'nothing was late, so nothing was tested');
    await it.engine.dispose();
  });

  testWidgets('rule 6: snapshots before events, and Ended in its place', (
    tester,
  ) async {
    if (busy) await _overload(tester);
    final it = _Watched();
    final said = <Object>[];
    int? turn;
    final wrong = <String>[];
    it.engine.snapshots.listen((snapshot) {
      turn = snapshot.videoWidth;
      said.add(snapshot);
    });
    it.engine.events.listen((event) {
      said.add(event);
      if (event is VideoSizeChanged && event.width != turn) {
        wrong.add('event ${event.width} came after snapshot $turn');
      }
    });
    unawaited(it.engine.open(_source(1), budget: BufferBudget.test));
    await it.untilReady();

    for (var round = 0; round < _rounds; round++) {
      said.clear();
      unawaited(it.engine.seekTo(it.engine.current.duration));
      await waitUntil(
        () => said.contains(const Ended()) && said.last is VideoSizeChanged,
        orSay: () => 'it never ended: ${it.engine.current}',
      );
      final end = said.indexOf(const Ended());
      final [before as PlayerSnapshot, _, after] = said.sublist(end - 1);
      expect(before.state, PlaybackState.ended);
      expect(after, VideoSizeChanged(before.videoWidth!, 1));
      expect(said.whereType<Ended>(), hasLength(1));
      unawaited(it.engine.seekTo(Duration.zero));
      await it.untilReady();
    }
    expect(wrong, isEmpty);
    await it.engine.dispose();
  });

  testWidgets('rule 14: calls are carried out in the order made', (
    tester,
  ) async {
    if (busy) await _overload(tester);
    for (var round = 0; round < _rounds; round++) {
      // The first calls are made before there is a native player.
      final it = _Watched();
      final engine = it.engine;
      final made = <String>[];
      void call(String name, Future<void> Function() call) {
        made.add(name);
        unawaited(call());
      }

      Future<void> compare() async {
        final stats = await engine.stats();
        expect(stats.extra['calls'], made.join(', '), reason: 'round $round');
        made.clear();
      }

      void open() => call(
        'open',
        () => engine.open(_source(1), budget: BufferBudget.test),
      );
      void seekTo(int milliseconds) => call(
        'seekTo $milliseconds',
        () => engine.seekTo(Duration(milliseconds: milliseconds)),
      );

      open();
      call('setRate 1.5', () => engine.setRate(1.5));
      call('pause', engine.pause);
      call('setVolume 0.5', () => engine.setVolume(0.5));
      open();
      call('play', engine.play);
      await compare();

      await it.untilReady();
      seekTo(5000);
      call('pause', engine.pause);
      seekTo(1000);
      call('setRate 2.0', () => engine.setRate(2));
      open();
      call('play', engine.play);
      await compare();
      await engine.dispose();
    }
  });
}

void _realPlugin(bool busy) {
  testWidgets('the engine says where it is before it answers', (tester) async {
    if (busy) await _overload(tester);
    final host = SkyPlayerHostApi();
    final ear = _Ear();
    // The next engine takes this place back.
    SkyPlayerEventApi.setUp(ear);
    final id = await host.create();
    for (var round = 1; round <= _rounds; round++) {
      ear.snapshots.clear();
      await host.open(id, _request(round));
      expect(ear.snapshots.map((it) => it.openId), contains(round));
      ear.snapshots.clear();
      await host.seekTo(id, round, 5000, false);
      expect(ear.snapshots.map((it) => it.seekId), contains(round));
    }
    await host.dispose(id);
  });
}

/// An engine in front of `RestlessProbe`.
final class _Watched {
  _Watched() {
    SkyPlayerEventApi.setUp(ear, messageChannelSuffix: 'restless');
  }

  /// Hears all that the native side says, just before [engine] does.
  final ear = _Ear();

  final engine = PigeonPlayerEngine(
    initialCapabilities: kAndroidInitialCapabilities,
    surfaceBuilder: (_, _) => const SizedBox(),
    api: SkyPlayerHostApi(messageChannelSuffix: 'restless'),
  );

  bool get isReady => engine.current.state == PlaybackState.ready;

  Future<void> untilReady() => waitUntil(
    () => isReady,
    orSay: () => 'it never got ready: ${engine.current}',
  );
}

/// Hears what comes over the raw bridge.
final class _Ear implements SkyPlayerEventApi {
  final snapshots = <SnapshotMessage>[];

  /// The moment and the call each message names, or its turn if it has one.
  final heard = <String>[];

  /// Is told the source and the seek of each snapshot.
  void Function(int? source, int seekId)? onSnapshotOf;

  @override
  Future<void> onSnapshot(int playerId, SnapshotMessage snapshot) async {
    snapshots.add(snapshot);
    final turn = snapshot.videoWidth;
    heard.add(turn == null ? '${snapshot.route} ${snapshot.openId}' : '$turn');
    onSnapshotOf?.call(snapshot.videoHeight, snapshot.seekId);
  }

  @override
  Future<void> onEvent(int playerId, EventMessage event) async =>
      heard.add('${event.width}');
}

RemoteSource _source(int number) => RemoteSource(
  uri: Uri.parse('http://10.0.2.2/$number'),
  mediaType: MediaType.progressive,
);

OpenRequest _request(int number) => OpenRequest(
  openId: number,
  source: sourceToMessage(_source(number)),
  autoPlay: true,
  budget: budgetToMessage(BufferBudget.test),
  preferences: preferencesToMessage(const TrackPreferences()),
  keepPicture: false,
);

/// Runs [round] fifty times, each at another point of what else goes on, and
/// prints how often it heard which order. In all of them each list of [inTurn]
/// has to come in its order.
Future<void> _repeat(
  String what,
  Future<List<String>> Function() round,
  List<List<String>> inTurn,
) async {
  final seen = <String, int>{};
  for (var i = 0; i < _rounds; i++) {
    await _pause(i % 7);
    final heard = await round();
    seen.update('$heard', (times) => times + 1, ifAbsent: () => 1);
    for (final some in inTurn) {
      expect(heard.where(some.contains), some, reason: '$what: $heard');
    }
  }
  for (final MapEntry(key: order, value: times) in seen.entries) {
    debugPrint('ORDER $what: $times x $order');
  }
}

Future<void> _pause(int milliseconds) =>
    Future.delayed(Duration(milliseconds: milliseconds));

/// Gives the device too much to do until the test ends: Dart works in bursts
/// longer than a frame, native code holds the main thread up, and each frame
/// has something new to draw.
Future<void> _overload(WidgetTester tester) async {
  await tester.pumpWidget(const _Turning());
  await holdUpMainThread(true);
  final bursts = Timer.periodic(const Duration(milliseconds: 33), (_) {
    final burst = Stopwatch()..start();
    while (burst.elapsedMilliseconds < 20) {}
  });
  addTearDown(() async {
    bursts.cancel();
    await holdUpMainThread(false);
  });
}

class _Turning extends StatefulWidget {
  const _Turning();

  @override
  State<_Turning> createState() => _TurningState();
}

class _TurningState extends State<_Turning>
    with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turns,
    child: const ColoredBox(color: Color(0xFF3366FF)),
  );
}
