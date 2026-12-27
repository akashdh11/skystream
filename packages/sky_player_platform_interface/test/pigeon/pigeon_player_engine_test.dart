import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

import 'messages.dart';

/// The native side. It records each call with its arguments.
class FakeHostApi implements SkyPlayerHostApi {
  FakeHostApi({this.id = 7});

  /// The native player's id.
  final int id;
  final calls = <String>[];
  OpenRequest? lastOpen;

  /// A call named here waits for its completer, or fails with its error.
  final waits = <String, Completer<void>>{};
  final errors = <String, PlatformException>{};

  /// Its capabilities. It answers nothing when it has none.
  CapabilitiesMessage? native;

  /// What `seekPreview` answers.
  Uint8List? picture = Uint8List.fromList([1, 2, 3]);

  /// What `goOnFrom`, `addSubtitle` and `enterPictureInPicture` answer.
  bool succeeds = true;

  Future<T> _answer<T>(String name, List<Object?> arguments, T answer) async {
    calls.add([name, ...arguments].join(':'));
    await waits[name]?.future;
    if (errors[name] case final error?) throw error;
    return answer;
  }

  @override
  Future<int> create() => _answer('create', [], id);

  @override
  Future<CapabilitiesMessage> capabilities(int playerId) => switch (native) {
    final native? => _answer('capabilities', [playerId], native),
    null => Completer<CapabilitiesMessage>().future,
  };

  @override
  Future<CapabilitiesMessage> capabilitiesFor(
    int playerId,
    SourceMessage source,
  ) => _answer('capabilitiesFor', [
    playerId,
    source.uri,
  ], capabilitiesMessage()..name = 'for ${source.uri}');

  @override
  Future<void> open(int playerId, OpenRequest request) {
    lastOpen = request;
    return _answer('open', [
      playerId,
      request.openId,
      request.source.uri,
    ], null);
  }

  @override
  Future<void> preload(
    int playerId,
    SourceMessage source,
    BudgetMessage budget,
  ) => _answer('preload', [playerId, source.uri, budget.maxBytes], null);

  @override
  Future<bool> goOnFrom(int playerId, SourceMessage source) =>
      _answer('goOnFrom', [playerId, source.uri], succeeds);

  @override
  Future<void> configure(int playerId, OptionsMessage options) =>
      _answer('configure', [playerId, options.decoderMode.name], null);

  @override
  Future<bool> addSubtitle(int playerId, SubtitleMessage subtitle) =>
      _answer('addSubtitle', [playerId, subtitle.uri], succeeds);

  @override
  Future<void> setSubtitleStyle(int playerId, SubtitleStyleMessage style) =>
      _answer('setSubtitleStyle', [playerId, style.fontScale], null);

  @override
  Future<void> setMediaMetadata(int playerId, MediaMetadataMessage? metadata) =>
      _answer('setMediaMetadata', [playerId, metadata?.title], null);

  @override
  Future<bool> enterPictureInPicture(int playerId) =>
      _answer('enterPictureInPicture', [playerId], succeeds);

  @override
  Future<Uint8List?> seekPreview(int playerId, int positionMs, int maxWidth) =>
      _answer('seekPreview', [playerId, positionMs, maxWidth], picture);

  @override
  Future<StatsMessage> stats(int playerId) => _answer('stats', [
    playerId,
  ], StatsMessage(droppedFrames: 3, route: 'native', extra: {}));

  /// Every other call: plain arguments in, nothing out.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = RegExp('"(.*)"').firstMatch('${invocation.memberName}')![1]!;
    return _answer<void>(name, [
      for (final argument in invocation.positionalArguments)
        argument is Enum ? argument.name : argument,
    ], null);
  }
}

/// The capabilities of an engine that can do nothing.
const _nothing = EngineCapabilities(
  name: 'nothing',
  decoderModes: {},
  videoFits: {},
);

/// Native player [id] tells Dart something, by the channel it really uses.
Future<void> _send(String method, int id, Object message) async {
  const codec = SkyPlayerEventApi.pigeonChannelCodec;
  final reply = await TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .handlePlatformMessage(
        'dev.flutter.pigeon.sky_player_platform_interface.SkyPlayerEventApi'
        '.$method',
        codec.encodeMessage([id, message]),
        null,
      );
  expect(codec.decodeMessage(reply), isEmpty, reason: 'no error on the way');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const five = Duration(seconds: 5);
  const nine = Duration(seconds: 9);
  final a = LocalSource(Uri.parse('file:///a.mkv'));
  final b = LocalSource(Uri.parse('file:///b.mkv'));
  final english = ExternalSubtitle(uri: Uri.parse('https://a/en.srt'));
  final broken = PlatformException(
    code: 'broken',
    message: 'No decoder left for https://a/film?key=1',
  );

  /// [broken] as the app's error log gets it.
  const brokenInLog =
      'PlatformException(broken, No decoder left for https://…, null, null)';

  /// What went to the app's error log.
  final logged = <String>[];
  final log = FlutterError.onError;
  setUp(() {
    logged.clear();
    FlutterError.onError = (details) => logged.add('${details.exception}');
  });
  tearDown(() {
    FlutterError.onError = log;
    debugMonotonicMicros = null;
    expect(logged, isEmpty, reason: 'a test takes the errors it expects');
  });

  void expectLogged(List<String> errors) {
    expect(logged, errors);
    logged.clear();
  }

  PigeonPlayerEngine engine(
    FakeHostApi api, {
    EngineCapabilities capabilities = FakePlayerEngine.everything,
  }) => PigeonPlayerEngine(
    initialCapabilities: capabilities,
    surfaceBuilder: (context, id) => SizedBox(key: ValueKey('surface-$id')),
    api: api,
  );

  Future<void> snapshot(SnapshotMessage message) =>
      _send('onSnapshot', 7, message);
  Future<void> event(EventMessage message) => _send('onEvent', 7, message);

  /// All it says from now on.
  (List<PlayerSnapshot>, List<PlayerEvent>) listenTo(PlayerEngine e) {
    final snapshots = <PlayerSnapshot>[];
    final events = <PlayerEvent>[];
    e.snapshots.listen(snapshots.add);
    e.events.listen(events.add);
    return (snapshots, events);
  }

  test('it makes one native player and sends it every call', () async {
    final api = FakeHostApi();
    final e = engine(api);
    await e.configure(
      const EngineOptions(decoderMode: DecoderMode.hwOnly, seekPreviews: true),
    );
    await e.open(a, budget: BufferBudget.test);
    await snapshot(snapshotMessage(openId: 1));
    await e.preload(b, budget: BufferBudget.test);
    expect(await e.goOnFrom(b), isTrue);
    await e.play();
    await e.pause();
    await e.seekTo(nine, mode: SeekMode.keyframe);
    await e.seekTo(five);
    await e.seekToLiveEdge();
    await e.setScrubbing(true);
    expect(await e.seekPreview(nine, maxWidth: 320), api.picture);
    await e.frameStep(backward: true);
    await e.setRate(1.5);
    await e.setVolume(0.5);
    await e.selectTrack(const TrackRef.auto(TrackType.video));
    await e.selectSecondarySubtitle(const TrackRef(TrackType.text, 't1'));
    await e.selectSecondarySubtitle(null);
    expect(await e.addSubtitle(english), isTrue);
    await e.setSubtitleStyle(const SubtitleStyle(fontScale: 1.25));
    await e.setSubtitleInsets(
      bottomFraction: 0.2,
      leftFraction: 0.3,
      rightFraction: 0.4,
    );
    await e.setSubtitleEncoding('utf-8');
    await e.setDelays(audio: five, subtitles: nine);
    await e.setVideoFit(VideoFit.crop);
    await e.setVideoTransform(scale: 2, panX: 0.1, panY: 0.3);
    expect(await e.enterPictureInPicture(), isTrue);
    await e.setAutoPip(true);
    await e.setBackgroundPlayback(true);
    await e.setMediaMetadata(const MediaMetadata(title: 'Episode 1'));
    expect((await e.stats()).droppedFrames, 3);
    await e.stop();
    await e.dispose();
    expect(api.calls, [
      'create',
      'configure:7:hwOnly',
      'open:7:1:file:///a.mkv',
      'preload:7:file:///b.mkv:1048576',
      'goOnFrom:7:file:///b.mkv',
      'play:7',
      'pause:7',
      'seekTo:7:1:9000:true',
      'seekTo:7:2:5000:false',
      'seekToLiveEdge:7',
      'setScrubbing:7:true',
      'seekPreview:7:9000:320',
      'frameStep:7:true',
      'setRate:7:1.5',
      'setVolume:7:0.5',
      'selectTrack:7:video:auto',
      'selectSecondarySubtitle:7:t1',
      'selectSecondarySubtitle:7:null',
      'addSubtitle:7:https://a/en.srt',
      'setSubtitleStyle:7:1.25',
      'setSubtitleInsets:7:0.2:0.3:0.4',
      'setSubtitleEncoding:7:utf-8',
      'setDelays:7:5000:9000',
      'setVideoFit:7:crop',
      'setVideoTransform:7:2.0:0.1:0.3',
      'enterPictureInPicture:7',
      'setAutoPip:7:true',
      'setBackgroundPlayback:7:true',
      'setMediaMetadata:7:Episode 1',
      'stats:7',
      'stop:7',
      'dispose:7',
    ]);
  });

  test('an open carries everything it was given', () async {
    final api = FakeHostApi();
    final e = engine(api);
    await e.open(
      a,
      start: five,
      autoPlay: false,
      budget: BufferBudget.test,
      preferences: const TrackPreferences(audioLanguages: ['hi']),
      metadata: const MediaMetadata(title: 'Episode 1'),
      liveTargetOffset: nine,
      keepPicture: true,
    );
    final request = api.lastOpen!;
    expect(request.source, sourceToMessage(a));
    expect(request.startMs, 5000);
    expect(request.autoPlay, isFalse);
    expect(request.budget, budgetToMessage(BufferBudget.test));
    expect(request.preferences.audioLanguages, ['hi']);
    expect(request.metadata!.title, 'Episode 1');
    expect(request.liveTargetOffsetMs, 9000);
    expect(request.keepPicture, isTrue);

    await e.open(b, budget: BufferBudget.test);
    expect(api.lastOpen!.openId, 2);
    expect(api.lastOpen!.startMs, isNull);
    expect(api.lastOpen!.metadata, isNull);
    expect(api.lastOpen!.liveTargetOffsetMs, isNull);
    expect(api.lastOpen!.keepPicture, isFalse);
    await e.dispose();
  });

  test('calls made while the native player starts keep their order', () async {
    final api = FakeHostApi()
      ..native = capabilitiesMessage()
      ..waits['create'] = Completer();
    final e = engine(api);
    final calls = [
      e.setVolume(0.5),
      e.open(a, budget: BufferBudget.test),
      e.setRate(2),
      e.stop(),
    ];
    await pumpEventQueue();
    expect(api.calls, ['create']);
    api.waits['create']!.complete();
    await Future.wait(calls);
    expect(api.calls, [
      'create',
      'capabilities:7',
      'setVolume:7:0.5',
      'open:7:1:file:///a.mkv',
      'setRate:7:2.0',
      'stop:7',
    ]);
    await e.dispose();
  });

  test('a guarded call is refused here, and the native side never hears of '
      'it', () async {
    final api = FakeHostApi();
    final e = engine(api, capabilities: _nothing);
    await e.configure(const EngineOptions(seekPreviews: true));
    final guarded = <Future<void> Function()>[
      e.seekToLiveEdge,
      () => e.setScrubbing(true),
      e.frameStep,
      () => e.setRate(2),
      () => e.setVolume(1.5),
      () => e.selectSecondarySubtitle(const TrackRef(TrackType.text, 't1')),
      () => e.addSubtitle(english),
      () => e.setSubtitleEncoding('utf-8'),
      () => e.setDelays(audio: five),
      () => e.setVideoFit(VideoFit.crop),
      () => e.setVideoTransform(scale: 2),
      e.enterPictureInPicture,
      () => e.setAutoPip(true),
      () => e.setBackgroundPlayback(true),
      e.stats,
    ];
    for (final call in guarded) {
      await expectLater(call(), throwsUnsupportedError);
    }
    await e.preload(a, budget: BufferBudget.test);
    expect(await e.seekPreview(five, maxWidth: 320), isNull);
    expect(api.calls, ['create', 'configure:7:auto']);

    await e.dispose();
    for (final call in guarded) {
      await expectLater(call(), throwsStateError, reason: 'the first reason');
    }
  });

  test('a file the engine cannot read, a link it cannot go on from, and a '
      'picture-in-picture window the system refuses, answer false', () async {
    final api = FakeHostApi()..succeeds = false;
    final e = engine(api);
    expect(await e.goOnFrom(b), isFalse);
    expect(await e.addSubtitle(english), isFalse);
    expect(await e.enterPictureInPicture(), isFalse);
    await e.dispose();
  });

  test(
    'a link that goes on counts only for the film it was meant for',
    () async {
      final api = FakeHostApi()..waits['goOnFrom'] = Completer();
      final e = engine(api);
      await e.open(a, budget: BufferBudget.test);
      final goesOn = e.goOnFrom(b);
      await pumpEventQueue();
      await e.open(b, budget: BufferBudget.test);
      api.waits['goOnFrom']!.complete();
      expect(await goesOn, isFalse);
      await e.dispose();
    },
  );

  test('a native error goes to the error log, and the app goes on', () async {
    final api = FakeHostApi();
    final e = engine(api);
    await e.configure(const EngineOptions(seekPreviews: true));
    for (final call in [
      'pause',
      'setRate',
      'addSubtitle',
      'enterPictureInPicture',
      'stats',
      'capabilitiesFor',
      'seekPreview',
      'dispose',
    ]) {
      api.errors[call] = broken;
    }
    await e.pause();
    await e.setRate(2);
    expect(await e.addSubtitle(english), isFalse);
    expect(await e.enterPictureInPicture(), isFalse);
    expect(await e.stats(), const PlaybackStats());
    expect(await e.capabilitiesFor(a), e.capabilities);
    expect(await e.seekPreview(five, maxWidth: 320), isNull);
    await e.dispose();
    expectLogged(List.filled(8, brokenInLog));
  });

  test('the log gets nothing of an address but its scheme', () async {
    final api = FakeHostApi()
      ..errors['pause'] = PlatformException(
        // Swift puts the whole description here, and Kotlin the cause below.
        code: "refused: http://me:wo/rd@b.example/it's/t0ken/1.ts?a=1",
        message: r'No answer for "HTTPS:\/\/c.example\/t0ken\/x" at line 3',
        details: 'Cause: smb://nas/t0ken/film.mkv at a.b.C.open(C.kt:12)',
        stacktrace: 'at a.b.C.open(C.kt:12) file:///t0ken',
      );
    final e = engine(api);
    await e.pause();
    expectLogged([
      'PlatformException(refused: http://…, '
          r'No answer for "HTTPS:\/\/…" at line 3, '
          'Cause: smb://… at a.b.C.open(C.kt:12), '
          'at a.b.C.open(C.kt:12) file://…)',
    ]);
    await e.dispose();
  });

  group('snapshots and events', () {
    test('reach the engine they are for', () async {
      final seven = engine(FakeHostApi());
      final eight = engine(FakeHostApi(id: 8));
      await seven.play(); // The native players are there now.
      await eight.play();
      debugMonotonicMicros = 5000000;
      final (snapshots, events) = listenTo(seven);
      final (others, _) = listenTo(eight);

      await snapshot(snapshotMessage(openId: 0, seconds: 1));
      await event(
        EventMessage(
          openId: 0,
          kind: EventKindMessage.tracksChanged,
          tracks: [trackMessage('a:0:0', 'Hindi')],
        ),
      );
      await pumpEventQueue();
      expect(snapshots, hasLength(1));
      expect(snapshots.single.clock.anchorMicros, 5000000);
      expect(seven.current, snapshots.single);
      expect(seven.current.state, PlaybackState.ready);
      expect(events.single, isA<TracksChanged>());
      expect(seven.tracks.single.label, 'Hindi');
      expect(others, isEmpty);

      await seven.dispose();
      await _send('onSnapshot', 8, snapshotMessage(openId: 0, seconds: 2));
      await pumpEventQueue();
      expect(others, hasLength(1), reason: 'only the other one has gone');
      await eight.dispose();
    });

    test('of the old source are dropped once another one opens', () async {
      final e = engine(FakeHostApi());
      await e.open(a, budget: BufferBudget.test);
      await snapshot(snapshotMessage(openId: 1, seconds: 42, volume: 0.4));
      await event(
        EventMessage(
          openId: 1,
          kind: EventKindMessage.tracksChanged,
          tracks: [trackMessage('a:0:0', 'Hindi')],
        ),
      );
      await pumpEventQueue();
      final (snapshots, events) = listenTo(e);

      final opened = e.open(b, start: five, budget: BufferBudget.test);
      // At once, before the native side knows.
      expect(e.current.state, PlaybackState.opening);
      expect(e.current.clock.anchor, five);
      expect(e.current.volume, 0.4);
      expect(e.tracks, isEmpty);

      await snapshot(snapshotMessage(openId: 1, seconds: 43));
      for (final late in [
        EventMessage(openId: 1, kind: EventKindMessage.failed),
        EventMessage(
          openId: 1,
          kind: EventKindMessage.tracksChanged,
          tracks: [trackMessage('a:0:0', 'Hindi')],
        ),
        EventMessage(
          openId: 1,
          kind: EventKindMessage.videoSizeChanged,
          width: 1,
          height: 1,
        ),
        EventMessage(openId: 1, kind: EventKindMessage.cuesChanged, cues: []),
        EventMessage(
          openId: 1,
          kind: EventKindMessage.decoderSelected,
          decoderTrackType: TrackTypeMessage.video,
          decoderName: 'old',
          decoderHardware: true,
        ),
      ]) {
        await event(late);
      }
      expect(e.tracks, isEmpty);
      await opened;
      await snapshot(snapshotMessage(openId: 2, seconds: 5));
      await pumpEventQueue();
      expect(
        [for (final s in snapshots) '${s.state.name} ${s.clock.anchor}'],
        ['opening $five', 'ready $five'],
      );
      expect(events, isEmpty);
      await e.dispose();
    });

    test('that are not about a source always arrive', () async {
      final e = engine(FakeHostApi());
      await e.open(a, budget: BufferBudget.test);
      await e.open(b, budget: BufferBudget.test);
      final (_, events) = listenTo(e);
      await event(
        EventMessage(
          openId: 1,
          kind: EventKindMessage.pipChanged,
          pipActive: true,
        ),
      );
      await event(
        EventMessage(
          openId: 1,
          kind: EventKindMessage.remoteCommand,
          remoteAction: RemoteActionMessage.pause,
          remoteHandled: true,
        ),
      );
      await event(
        EventMessage(
          openId: 1,
          kind: EventKindMessage.capabilitiesChanged,
          capabilities: capabilitiesMessage(),
        ),
      );
      await pumpEventQueue();
      expect(events, [
        const PipChanged(true),
        const RemoteCommand(RemoteAction.pause, handled: true),
        CapabilitiesChanged(e.capabilities),
      ]);
      expect(e.capabilities.name, 'native');
      await e.dispose();
    });

    test('there are no tracks once nothing is open', () async {
      final e = engine(FakeHostApi());
      await e.open(a, budget: BufferBudget.test);
      await event(
        EventMessage(
          openId: 1,
          kind: EventKindMessage.tracksChanged,
          tracks: [trackMessage('a:0:0', 'Hindi')],
        ),
      );
      expect(e.tracks, hasLength(1));
      await e.stop();
      await snapshot(
        snapshotMessage(openId: 1, state: PlaybackStateMessage.idle),
      );
      expect(e.tracks, isEmpty);
      await e.dispose();
    });
  });

  group('a seek', () {
    late FakeHostApi api;
    late PigeonPlayerEngine e;

    setUp(() async {
      debugMonotonicMicros = 0;
      api = FakeHostApi();
      e = engine(api);
      await e.open(a, budget: BufferBudget.test);
      await snapshot(snapshotMessage(openId: 1, seconds: 100));
    });
    tearDown(() => e.dispose());

    String shown() =>
        '${e.current.state.name} ${e.current.clock.anchor.inSeconds}'
        '${e.current.clock.playing ? ' moving' : ''}';

    test('shows its target until the native side has taken it', () async {
      final seek = e.seekTo(five);
      expect(shown(), 'buffering 5');
      // Sent before the native side knew of the seek.
      await snapshot(snapshotMessage(openId: 1, seconds: 101, volume: 0.4));
      expect(shown(), 'buffering 5');
      expect(e.current.volume, 0.4);
      await seek;
      expect(shown(), 'buffering 5', reason: 'it has not landed yet');
      await snapshot(snapshotMessage(openId: 1, seekId: 1, seconds: 5));
      expect(shown(), 'ready 5 moving');
    });

    test('may have landed before its call is answered', () async {
      api.waits['seekTo'] = Completer();
      final seek = e.seekTo(five);
      await snapshot(snapshotMessage(openId: 1, seekId: 1, seconds: 5));
      expect(shown(), 'ready 5 moving');
      api.waits['seekTo']!.complete();
      await seek;
      expect(shown(), 'ready 5 moving');
    });

    test('is judged by the last of several', () async {
      await e.seekTo(five);
      await e.seekTo(nine);
      await snapshot(snapshotMessage(openId: 1, seekId: 1, seconds: 5));
      expect(shown(), 'buffering 9', reason: 'that was the first one');
      await snapshot(snapshotMessage(openId: 1, seekId: 2, seconds: 9));
      expect(shown(), 'ready 9 moving');
    });

    for (final taken in [false, true]) {
      test(
        'back from the live edge, and another one, count from the same edge, '
        'the first one ${taken ? 'taken' : 'not taken yet'}',
        () async {
          // The edge is at 102 s.
          String live() =>
              '${shown()}, ${e.current.liveOffset?.inSeconds} behind'
              '${e.current.atLiveEdge ? ', live' : ''}';
          const seconds = Duration(seconds: 1);
          await snapshot(
            snapshotMessage(openId: 1, seconds: 100, behindLive: 2),
          );
          expect(live(), 'ready 100 moving, 2 behind, live');

          await e.seekTo(seconds * 90);
          expect(live(), 'buffering 90, 12 behind');
          final first = taken
              ? snapshotMessage(
                  openId: 1,
                  seekId: 1,
                  seconds: 90,
                  behindLive: 12,
                  state: PlaybackStateMessage.buffering,
                  playing: false,
                )
              : snapshotMessage(openId: 1, seconds: 100, behindLive: 2);
          await snapshot(first);
          expect(live(), 'buffering 90, 12 behind');

          await e.seekTo(seconds * 80);
          expect(live(), 'buffering 80, 22 behind');
          await snapshot(first);
          expect(live(), 'buffering 80, 22 behind');
        },
      );
    }

    test('that the native side refuses gives the position back', () async {
      api.errors['seekTo'] = broken;
      await e.seekTo(five);
      expect(shown(), 'ready 100 moving');
      await snapshot(snapshotMessage(openId: 1, seconds: 101));
      expect(shown(), 'ready 101 moving', reason: 'no seek waits any more');
      expectLogged([brokenInLog]);
    });

    test('that is refused changes nothing about a newer one', () async {
      api
        ..errors['seekTo'] = broken
        ..waits['seekTo'] = Completer();
      final first = e.seekTo(five);
      await pumpEventQueue();
      final refused = api.waits.remove('seekTo')!;
      final second = e.seekTo(nine);
      refused.complete();
      await first;
      expect(shown(), 'buffering 9');
      api.errors.clear();
      await second;
      expect(shown(), 'buffering 9');
      expectLogged([brokenInLog]);
    });

    test('is over when another source opens, refused or not', () async {
      api
        ..errors['seekTo'] = broken
        ..waits['seekTo'] = Completer();
      final seek = e.seekTo(nine);
      final opened = e.open(b, budget: BufferBudget.test);
      await snapshot(snapshotMessage(openId: 2, seconds: 1));
      expect(shown(), 'ready 1 moving');
      await snapshot(snapshotMessage(openId: 2, seconds: 2));
      api.waits['seekTo']!.complete();
      await Future.wait([seek, opened]);
      expect(shown(), 'ready 2 moving');
      expectLogged([brokenInLog]);
    });

    Future<void> atEnd({int seekId = 0, bool isSeekable = true}) => snapshot(
      snapshotMessage(
        openId: 1,
        seekId: seekId,
        seconds: 200,
        state: PlaybackStateMessage.ended,
        playing: false,
        isSeekable: isSeekable,
      ),
    );

    test('undoes an end that came before it', () async {
      final (_, events) = listenTo(e);
      await e.seekTo(five);
      await atEnd();
      await snapshot(snapshotMessage(openId: 1, seekId: 1, seconds: 5));
      await pumpEventQueue();
      expect(shown(), 'ready 5 moving');
      expect(events, isEmpty);

      await atEnd(seekId: 1);
      await pumpEventQueue();
      expect(shown(), 'ended 200');
      expect(events, [const Ended()], reason: 'this one came after the seek');
    });

    for (final (name, last) in [
      ('stays at', () => atEnd(seekId: 1)),
      ("can't leave", () => atEnd(isSeekable: false)),
    ]) {
      test('loses no end that the player $name', () async {
        final (_, events) = listenTo(e);
        await e.seekTo(five);
        await atEnd();
        await pumpEventQueue();
        expect(shown(), 'buffering 5');
        expect(events, isEmpty);
        await last();
        await pumpEventQueue();
        expect(shown(), 'ended 200');
        expect(events, [const Ended()]);
      });
    }

    test('that is refused loses no end either', () async {
      final (_, events) = listenTo(e);
      api
        ..errors['seekTo'] = broken
        ..waits['seekTo'] = Completer();
      final seek = e.seekTo(five);
      await atEnd();
      api.waits['seekTo']!.complete();
      await seek;
      await pumpEventQueue();
      expect(shown(), 'ended 200');
      expect(events, [const Ended()]);
      expectLogged([brokenInLog]);
    });

    test('does nothing where the source has none', () async {
      await snapshot(
        snapshotMessage(openId: 1, seconds: 100, isSeekable: false),
      );
      await e.seekTo(five);
      expect(shown(), 'ready 100 moving');
      expect(api.calls.last, 'open:7:1:file:///a.mkv');
    });
  });

  group('a picture for the seek bar', () {
    late FakeHostApi api;
    late PigeonPlayerEngine e;

    setUp(() async {
      api = FakeHostApi();
      e = engine(api);
      await e.configure(const EngineOptions(seekPreviews: true));
      await e.open(a, budget: BufferBudget.test);
      api.calls.clear();
    });

    test('may be missing', () async {
      api.picture = null;
      expect(await e.seekPreview(five, maxWidth: 320), isNull);
      expect(api.calls, ['seekPreview:7:5000:320']);
      await e.dispose();
    });

    test('is asked for only while the option is on', () async {
      await e.configure(const EngineOptions());
      expect(await e.seekPreview(five, maxWidth: 320), isNull);
      expect(api.calls, ['configure:7:auto']);
      await e.dispose();
    });

    final ends = <String, Future<void> Function()>{
      'a newer call': () => e.seekPreview(nine, maxWidth: 320),
      'an open': () => e.open(b, budget: BufferBudget.test),
      'stop': () => e.stop(),
      'dispose': () => e.dispose(),
    };
    for (final MapEntry(key: name, value: end) in ends.entries) {
      test('is not waited for after $name', () async {
        api.waits['seekPreview'] = Completer(); // It never answers.
        final waiting = e.seekPreview(five, maxWidth: 320);
        await pumpEventQueue();
        api.waits.clear();
        await end();
        expect(await waiting, isNull);
      });
    }
  });

  group('a failure to start', () {
    test('is told by open, and other calls do nothing', () async {
      final api = FakeHostApi()..errors['create'] = broken;
      final e = engine(api);
      final (_, events) = listenTo(e);
      await e.configure(const EngineOptions(seekPreviews: true));
      await e.setVolume(0.5);
      expect(await e.addSubtitle(english), isFalse);
      expect(await e.enterPictureInPicture(), isFalse);
      expect(await e.stats(), const PlaybackStats());
      expect(await e.seekPreview(five, maxWidth: 320), isNull);
      expect(await e.capabilitiesFor(a), e.capabilities);
      await e.open(a, start: five, budget: BufferBudget.test);
      await pumpEventQueue();
      expect(e.current.state, PlaybackState.failed);
      expect(events, [
        const Failed(
          kind: FailureKind.unknown,
          message: 'The native player could not start',
        ),
      ]);
      await e.dispose();
      expect(api.calls, ['create']);
      expectLogged([brokenInLog]);
    });

    test('of one source is told as a failure of that source, in words that '
        'hold no address', () async {
      final api = FakeHostApi()..errors['open'] = broken;
      final e = engine(api);
      final (_, events) = listenTo(e);
      await e.open(a, budget: BufferBudget.test);
      await pumpEventQueue();
      expect(e.current.state, PlaybackState.failed);
      expect(events, [
        const Failed(
          kind: FailureKind.unknown,
          message: 'The native player could not open this source',
        ),
      ]);
      expectLogged([brokenInLog]);

      api.errors.clear();
      await e.open(b, budget: BufferBudget.test);
      expect(e.current.state, PlaybackState.opening);
      await e.dispose();
    });

    test('is forgotten when another source has opened since', () async {
      final api = FakeHostApi()
        ..errors['open'] = broken
        ..waits['open'] = Completer();
      final e = engine(api);
      final (_, events) = listenTo(e);
      final first = e.open(a, budget: BufferBudget.test);
      await pumpEventQueue();
      final refused = api.waits.remove('open')!;
      api.errors.clear();
      final second = e.open(b, budget: BufferBudget.test);
      api.errors['open'] = broken;
      refused.complete();
      await first;
      expect(e.current.state, PlaybackState.opening);
      expect(events, isEmpty);
      await second;
      await e.dispose();
      logged.clear();
    });

    test('is not told once the engine is disposed', () async {
      final api = FakeHostApi()
        ..errors['open'] = broken
        ..waits['open'] = Completer();
      final e = engine(api);
      final opened = e.open(a, budget: BufferBudget.test);
      await pumpEventQueue();
      final disposed = e.dispose();
      api.waits['open']!.complete();
      await Future.wait([opened, disposed]);
      expect(e.current.state, PlaybackState.opening);
      expectLogged([brokenInLog]);
    });

    test('may make a listener open the next source at once', () async {
      final api = FakeHostApi()..errors['open'] = broken;
      final e = engine(api);
      final (_, events) = listenTo(e);
      e.snapshots.listen((snapshot) {
        if (snapshot.state != PlaybackState.failed) return;
        api.errors.clear();
        unawaited(e.open(b, budget: BufferBudget.test));
      });
      await e.open(a, budget: BufferBudget.test);
      await pumpEventQueue();
      expect(e.current.state, PlaybackState.opening);
      expect(events, isEmpty, reason: 'the failure was of the first source');
      await e.dispose();
      expectLogged([brokenInLog]);
    });
  });

  group('capabilities', () {
    test(
      'are the initial ones until the native side has told its own',
      () async {
        final api = FakeHostApi()
          ..native = (capabilitiesMessage()..name = 'device');
        final e = engine(api, capabilities: _nothing);
        final (_, events) = listenTo(e);
        expect(e.capabilities, _nothing);
        await pumpEventQueue();
        expect(e.capabilities.name, 'device');
        expect(events, [CapabilitiesChanged(e.capabilities)]);
        await e.dispose();
      },
    );

    test('that are the same change nothing', () async {
      final api = FakeHostApi()
        ..native = (capabilitiesMessage()..name = _nothing.name);
      final e = engine(api, capabilities: _nothing);
      final (_, events) = listenTo(e);
      await pumpEventQueue();
      expect(api.calls, ['create', 'capabilities:7']);
      expect(events, isEmpty);
      await e.dispose();
    });

    test('that the native side told by itself are newer than its answer to '
        'the first question', () async {
      final api = FakeHostApi()
        ..native = (capabilitiesMessage()..name = 'old')
        ..waits['capabilities'] = Completer();
      final e = engine(api);
      await e.play();
      await event(
        EventMessage(
          openId: 0,
          kind: EventKindMessage.capabilitiesChanged,
          capabilities: capabilitiesMessage()..name = 'new',
        ),
      );
      api.waits['capabilities']!.complete();
      await pumpEventQueue();
      expect(e.capabilities.name, 'new');
      await e.dispose();
    });

    test('for a source come from the native side', () async {
      final e = engine(FakeHostApi());
      final forA = await e.capabilitiesFor(a);
      expect(forA.name, 'for file:///a.mkv');
      expect(e.capabilities, FakePlayerEngine.everything);
      await e.dispose();
    });
  });

  group('dispose', () {
    test('lets go of the native player, closes the streams and blocks later '
        'calls', () async {
      final api = FakeHostApi();
      final e = engine(api);
      var done = 0;
      e.snapshots.listen((_) {}, onDone: () => done++);
      e.events.listen((_) {}, onDone: () => done++);
      await e.dispose();
      await pumpEventQueue();
      expect(api.calls, ['create', 'dispose:7']);
      expect(done, 2);
      for (final call in <Future<void> Function()>[
        e.play,
        e.stop,
        () => e.open(a, budget: BufferBudget.test),
        () => e.preload(a, budget: BufferBudget.test),
        () => e.capabilitiesFor(a),
        () => e.configure(const EngineOptions()),
        () => e.seekTo(five),
        () => e.seekPreview(five, maxWidth: 320),
        e.dispose,
      ]) {
        await expectLater(call(), throwsStateError);
      }
      // Nothing listens any more, and nothing breaks.
      await snapshot(snapshotMessage(openId: 0));
      await event(
        EventMessage(
          openId: 0,
          kind: EventKindMessage.pipChanged,
          pipActive: true,
        ),
      );
    });

    test('while the native player starts, lets go of it once it is there, and '
        'drops the calls that waited', () async {
      final api = FakeHostApi()..waits['create'] = Completer();
      final e = engine(api);
      final waiting = [
        e.configure(const EngineOptions(seekPreviews: true)),
        e.open(a, budget: BufferBudget.test),
        e.stats(),
        e.enterPictureInPicture(),
        e.seekPreview(five, maxWidth: 320),
        e.capabilitiesFor(a),
      ];
      final disposed = e.dispose();
      api.waits['create']!.complete();
      await Future.wait([...waiting, disposed]);
      expect(api.calls, ['create', 'dispose:7']);
    });
  });

  group('the surface', () {
    final surface = find.byKey(const ValueKey('surface-7'));

    testWidgets('appears once the native player exists', (tester) async {
      final api = FakeHostApi()..waits['create'] = Completer();
      final e = engine(api);
      await tester.pumpWidget(Builder(builder: e.buildSurface));
      expect(surface, findsNothing);
      api.waits['create']!.complete();
      await tester.pumpAndSettle();
      expect(surface, findsOneWidget);
    });

    testWidgets('has no empty frame when it moves in the tree', (tester) async {
      final e = engine(FakeHostApi());
      await tester.pumpWidget(Builder(builder: e.buildSurface));
      await tester.pumpAndSettle();
      await tester.pumpWidget(Center(child: Builder(builder: e.buildSurface)));
      expect(surface, findsOneWidget);
    });

    testWidgets('of one engine never shows in the place of another', (
      tester,
    ) async {
      final seven = engine(FakeHostApi());
      await tester.pumpWidget(Builder(builder: seven.buildSurface));
      await tester.pumpAndSettle();
      expect(surface, findsOneWidget);
      final starting = FakeHostApi(id: 8)..waits['create'] = Completer();
      final eight = engine(starting);
      await tester.pumpWidget(Builder(builder: eight.buildSurface));
      expect(surface, findsNothing);
      starting.waits['create']!.complete();
      await tester.pumpAndSettle();
      expect(surface, findsNothing);
      expect(find.byKey(const ValueKey('surface-8')), findsOneWidget);
    });

    testWidgets('is an empty box once the engine is disposed', (tester) async {
      final starting = FakeHostApi()..waits['create'] = Completer();
      final e = engine(starting);
      await tester.pumpWidget(Builder(builder: e.buildSurface));
      unawaited(e.dispose());
      starting.waits['create']!.complete();
      await tester.pumpAndSettle();
      expect(surface, findsNothing);
      await tester.pumpWidget(Center(child: Builder(builder: e.buildSurface)));
      expect(surface, findsNothing);
    });

    testWidgets('stays empty when the native player cannot start', (
      tester,
    ) async {
      final e = engine(FakeHostApi()..errors['create'] = broken);
      await tester.pumpWidget(Builder(builder: e.buildSurface));
      await tester.pumpAndSettle();
      expect(surface, findsNothing);
      expect('${tester.takeException()}', brokenInLog);
    });
  });
}
