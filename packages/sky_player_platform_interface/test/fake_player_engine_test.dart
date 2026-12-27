import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

void main() {
  final file = LocalSource(Uri.parse('file:///a.mkv'));
  const five = Duration(seconds: 5);
  const nine = Duration(seconds: 9);

  tearDown(() => debugMonotonicMicros = null);

  test('it records calls in order with the agreed formats', () async {
    final e = FakePlayerEngine();
    await e.configure(const EngineOptions(decoderMode: DecoderMode.hwOnly));
    await e.open(file, start: five, budget: BufferBudget.test);
    await e.open(file, budget: BufferBudget.test, autoPlay: false);
    await e.preload(file, budget: BufferBudget.test);
    await e.goOnFrom(file);
    await e.play();
    await e.pause();
    await e.seekTo(nine);
    await e.seekTo(const Duration(seconds: 3), mode: SeekMode.keyframe);
    await e.seekToLiveEdge();
    await e.setScrubbing(true);
    await e.seekPreview(nine, maxWidth: 320);
    await e.frameStep();
    await e.frameStep(backward: true);
    await e.setRate(1.5);
    await e.setVolume(1.5);
    await e.selectTrack(const TrackRef.off(TrackType.text));
    await e.selectSecondarySubtitle(const TrackRef(TrackType.text, 't:1'));
    await e.selectSecondarySubtitle(null);
    await e.addSubtitle(ExternalSubtitle(uri: Uri.parse('https://a/en.srt')));
    await e.setSubtitleStyle(const SubtitleStyle(bold: true));
    await e.setSubtitleInsets(bottomFraction: 0.2);
    await e.setSubtitleInsets(rightFraction: 0.4);
    await e.setSubtitleEncoding('windows-1256');
    await e.setSubtitleEncoding(null);
    await e.setDelays(subtitles: const Duration(milliseconds: 250));
    await e.setVideoFit(VideoFit.crop);
    await e.setVideoTransform(scale: 1.5, panX: 0.1, panY: -0.2);
    expect(await e.enterPictureInPicture(), isTrue);
    await e.setAutoPip(true);
    await e.setBackgroundPlayback(true);
    await e.setMediaMetadata(const MediaMetadata(title: 'Episode 1'));
    await e.setMediaMetadata(null);
    await e.stop();
    await e.dispose();
    expect(e.calls, [
      'configure:hwOnly',
      'open:file:///a.mkv@5000',
      'open:file:///a.mkv@default:paused',
      'preload:file:///a.mkv',
      'goOnFrom:file:///a.mkv',
      'play',
      'pause',
      'seek:9000',
      'seek:3000:keyframe',
      'live-edge',
      'scrubbing:true',
      'preview:9000:320',
      'frame-step:forward',
      'frame-step:backward',
      'rate:1.5',
      'volume:1.5',
      'track:text:off',
      'secondary:t:1',
      'secondary:none',
      'subtitle:https://a/en.srt',
      'style',
      'insets:0.2',
      'insets:0.0:0.0:0.4',
      'encoding:windows-1256',
      'encoding:auto',
      'delays:0:250',
      'fit:crop',
      'transform:1.5:0.1:-0.2',
      'pip',
      'auto-pip:true',
      'background:true',
      'metadata:Episode 1',
      'metadata:none',
      'stop',
      'dispose',
    ]);
  });

  test('it remembers what it was given last', () async {
    final e = FakePlayerEngine();
    const options = EngineOptions(tunneling: true);
    const style = SubtitleStyle(bold: true);
    await e.configure(options);
    await e.setSubtitleStyle(style);
    await e.open(
      file,
      budget: BufferBudget.test,
      preferences: const TrackPreferences(audioLanguages: ['hi', 'en']),
      metadata: const MediaMetadata(title: 'Episode 1'),
    );
    expect(e.lastSource, file);
    expect(e.lastBudget, BufferBudget.test);
    expect(e.lastPreferences!.audioLanguages, ['hi', 'en']);
    expect(e.lastMetadata!.title, 'Episode 1');
    expect(e.lastOptions, options);
    expect(e.lastStyle, style);

    await e.open(file, budget: BufferBudget.test);
    expect(e.lastMetadata!.title, 'Episode 1', reason: 'null keeps it');
  });

  test('it refuses what its capabilities lack, and records nothing', () async {
    final e = FakePlayerEngine(
      capabilities: const EngineCapabilities(name: 'bare'),
    );
    final refused = <Future<void> Function()>[
      e.seekToLiveEdge,
      () => e.setScrubbing(true),
      e.frameStep,
      () => e.setRate(2),
      () => e.setVolume(1.5),
      () => e.selectSecondarySubtitle(const TrackRef(TrackType.text, 't:1')),
      () => e.addSubtitle(ExternalSubtitle(uri: Uri.parse('https://a/en.srt'))),
      () => e.setSubtitleEncoding('utf-8'),
      () => e.setDelays(audio: five),
      () => e.setDelays(subtitles: five),
      () => e.setVideoFit(VideoFit.crop),
      () => e.setVideoTransform(scale: 2),
      e.enterPictureInPicture,
      () => e.setAutoPip(true),
      () => e.setBackgroundPlayback(true),
      e.stats,
    ];
    for (final call in refused) {
      await expectLater(call(), throwsUnsupportedError);
    }
    expect(e.calls, isEmpty);

    final disposed = FakePlayerEngine(capabilities: e.capabilities);
    await disposed.dispose();
    await expectLater(disposed.frameStep(), throwsStateError);
    await expectLater(disposed.stats(), throwsStateError);

    // What changes nothing, and what an engine ignores, goes through.
    await e.setVolume(1);
    await e.setRate(1);
    await e.setVideoFit(VideoFit.fit);
    await e.setVideoTransform();
    await e.setDelays();
    await e.setScrubbing(false);
    await e.preload(file, budget: BufferBudget.test);
    await e.setMediaMetadata(null);
    expect(await e.seekPreview(five, maxWidth: 320), isNull);
    expect(e.calls, hasLength(9));
  });

  group('a picture for the seek bar', () {
    final picture = Uint8List.fromList([1, 2, 3]);
    late FakePlayerEngine e;

    setUp(() async {
      e = FakePlayerEngine()..pictureAt = (at) => at == five ? picture : null;
      await e.configure(const EngineOptions(seekPreviews: true));
      await e.open(file, budget: BufferBudget.test);
    });

    test('is the one a test gives for the position', () async {
      expect(await e.seekPreview(five, maxWidth: 320), picture);
      expect(await e.seekPreview(nine, maxWidth: 320), isNull);
      e.pictureAt = null;
      expect(await e.seekPreview(five, maxWidth: 320), isNull);
    });

    test('needs the capability and the option', () async {
      e.changeCapabilities(e.capabilities.copyWith(seekPreviews: false));
      expect(await e.seekPreview(five, maxWidth: 320), isNull);
      e.changeCapabilities(FakePlayerEngine.everything);
      await e.configure(const EngineOptions());
      expect(await e.seekPreview(five, maxWidth: 320), isNull);
    });

    final ends = <String, Future<void> Function()>{
      'a newer call': () => e.seekPreview(nine, maxWidth: 320),
      'an open': () => e.open(file, budget: BufferBudget.test),
      'stop': () => e.stop(),
      'dispose': () => e.dispose(),
    };
    for (final MapEntry(key: name, value: end) in ends.entries) {
      test('that still waits is ended by $name', () async {
        // It never answers for this position.
        e.pictureAt = (at) =>
            at == five ? Completer<Uint8List?>().future : null;
        final waiting = e.seekPreview(five, maxWidth: 320);
        await end();
        expect(await waiting, isNull);
      });
    }
  });

  test('it plays only what a test says, by the rules of the port', () async {
    debugMonotonicMicros = 0;
    final e = FakePlayerEngine();
    final states = <String>[];
    e.snapshots.listen(
      (s) => states.add(
        '${s.state.name} ${s.clock.anchor.inSeconds}'
        '${s.clock.playing ? ' moving' : ''}${s.paused ? ' paused' : ''}',
      ),
    );
    await e.open(file, start: five, budget: BufferBudget.test);
    expect(e.current.state, PlaybackState.opening);
    e.becomeReady(duration: const Duration(minutes: 40));
    debugMonotonicMicros = 2000000;
    await e.pause();
    await e.pause();
    await pumpEventQueue();
    await e.play();
    await pumpEventQueue();
    await e.frameStep();
    await pumpEventQueue();
    await e.seekTo(const Duration(minutes: 1));
    expect(e.current.state, PlaybackState.buffering);
    await e.play();
    await pumpEventQueue();
    e.becomeReady();
    debugMonotonicMicros = 3000000;
    e.end();
    await e.stop();
    await e.play();
    await pumpEventQueue();
    expect(states, [
      'opening 5',
      'ready 5 moving',
      'ready 7 paused',
      'ready 7 moving',
      'ready 7 paused',
      'buffering 60 paused',
      'buffering 60',
      'ready 60 moving',
      'ended 61',
      'idle 0',
    ]);
  });

  test(
    'what is asked for while it is put down counts from the return on',
    () async {
      debugMonotonicMicros = 0;
      final e = FakePlayerEngine();
      final told = <String>[];
      e.snapshots.listen(
        (s) => told.add(
          '${s.state.name} ${s.clock.anchor.inSeconds}'
          '${s.paused ? ' paused' : ''}${s.isDormant ? ' dormant' : ''}',
        ),
      );
      Future<void> comesBack() async {
        await pumpEventQueue();
        e.takeUp();
        await pumpEventQueue();
      }

      await e.open(file, budget: BufferBudget.test);
      e
        ..becomeReady()
        ..putDown();
      await comesBack();
      e.putDown();
      await e.pause();
      await e.seekTo(five);
      await comesBack();
      e.putDown();
      await e.play();
      await comesBack();
      e.putDown();
      // An open drops what still waits about the old source (rule 2).
      await pumpEventQueue();
      await e.open(file, budget: BufferBudget.test);
      await comesBack();
      expect(told, [
        'opening 0',
        'ready 0',
        'buffering 0 paused dormant',
        'buffering 0',
        'buffering 0 paused dormant',
        'buffering 5 paused dormant',
        'buffering 5 paused',
        'buffering 5 paused dormant',
        'buffering 5',
        'buffering 5 paused dormant',
        'opening 0 paused dormant',
        'opening 0',
      ]);
    },
  );

  group('what a call changes', () {
    late FakePlayerEngine e;

    setUp(() async {
      debugMonotonicMicros = 0;
      e = FakePlayerEngine();
      await e.open(file, budget: BufferBudget.test);
      e.becomeReady();
    });

    final changes = <String, Future<void> Function()>{
      'pause': () => e.pause(),
      'frameStep': () => e.frameStep(),
      'stop': () => e.stop(),
      'setRate': () => e.setRate(1.5),
      'setVolume': () => e.setVolume(0.4),
    };
    for (final MapEntry(key: name, value: call) in changes.entries) {
      test('shows only after its future has ended: $name', () async {
        final before = e.current;
        await call();
        expect(e.current, before);
        await pumpEventQueue();
        expect(e.current, isNot(before));
      });
    }

    test('about the old source is dropped once another one opens', () async {
      await e.pause();
      await e.stop();
      await e.open(file, budget: BufferBudget.test);
      await pumpEventQueue();
      expect(e.current.state, PlaybackState.opening);
      expect(e.current.paused, isFalse);
    });

    test('about volume and speed outlives the source', () async {
      await e.setVolume(0.4);
      await e.setRate(1.5);
      await e.open(file, budget: BufferBudget.test);
      await pumpEventQueue();
      expect(e.current.state, PlaybackState.opening);
      expect(e.current.volume, 0.4);
      expect(e.current.clock.rate, 1.5);
      await e.stop();
      await pumpEventQueue();
      expect(e.current.state, PlaybackState.idle);
      expect(e.current.volume, 0.4);
    });
  });

  test('a subtitle it can read is a track of its own, and selected', () async {
    final e = FakePlayerEngine();
    const embedded = TrackInfo(
      ref: TrackRef(TrackType.text, 't1'),
      label: 'English',
      selected: true,
    );
    const sound = TrackInfo(
      ref: TrackRef(TrackType.audio, 'a1'),
      label: 'Hindi',
      selected: true,
    );
    await e.open(file, budget: BufferBudget.test);
    e.setTracks(const [sound, embedded]);
    final added = ExternalSubtitle(
      uri: Uri.parse('https://a/kn.srt'),
      language: 'kn',
      label: 'Kannada',
    );
    e.canReadSubtitles = false;
    expect(await e.addSubtitle(added), isFalse);
    expect(e.tracks, hasLength(2));
    e.canReadSubtitles = true;
    expect(await e.addSubtitle(added), isTrue);
    expect(e.tracks, [
      sound,
      embedded.withSelected(false),
      const TrackInfo(
        ref: TrackRef(TrackType.text, 'https://a/kn.srt'),
        label: 'Kannada',
        language: 'kn',
        flags: {TrackFlag.external},
        selected: true,
      ),
    ]);

    // Once more it is the same track, on or off as it was.
    final before = e.tracks;
    expect(await e.addSubtitle(added), isTrue);
    expect(e.tracks, before);
    final off = [for (final track in before) track.withSelected(false)];
    e.setTracks(off);
    expect(await e.addSubtitle(added), isTrue);
    expect(e.tracks, off);
  });

  test('it goes on from another link where a test says so, unless something '
      'else comes meanwhile', () async {
    final link = LocalSource(Uri.file('/b.mkv'));
    final e = FakePlayerEngine();
    expect(await (e..canGoOn = true).goOnFrom(link), isFalse, reason: 'idle');
    await e.open(file, budget: BufferBudget.test);
    expect(await (e..canGoOn = false).goOnFrom(link), isFalse);
    expect(e.lastSource, file);
    expect(await (e..canGoOn = true).goOnFrom(link), isTrue);
    expect(e.lastSource, link);

    final answers = [Completer<void>(), Completer<void>()];
    var asked = 0;
    e.onGoOnFrom = () => answers[asked++].future;
    final (older, newer) = (e.goOnFrom(file), e.goOnFrom(link));
    for (final answer in answers) {
      answer.complete();
    }
    expect((await older, await newer), (false, true));

    e.onGoOnFrom = () => e.open(file, budget: BufferBudget.test);
    expect(await e.goOnFrom(link), isFalse);
    expect(e.lastSource, file);
  });

  test(
    'a subtitle that takes a while gives way to what comes meanwhile',
    () async {
      final added = ExternalSubtitle(uri: Uri.parse('https://a/kn.srt'));
      final e = FakePlayerEngine();
      e.onAddSubtitle = () => e.selectTrack(const TrackRef.off(TrackType.text));
      await e.open(file, budget: BufferBudget.test);
      expect(await e.addSubtitle(added), isTrue);
      expect(e.tracks.single.selected, isFalse);

      e
        ..setTracks(const [])
        ..onAddSubtitle = () => e.open(file, budget: BufferBudget.test);
      expect(await e.addSubtitle(added), isFalse);
      expect(e.tracks, isEmpty);
    },
  );

  test('a seek does nothing where the source has none', () async {
    final e = FakePlayerEngine()
      ..emit(const PlayerSnapshot(state: PlaybackState.ready, isLive: true));
    await e.seekTo(five);
    expect(e.calls, ['seek:5000']);
    expect(e.current.clock.anchor, Duration.zero);
  });

  test('snapshots and events reach listeners, and current follows', () async {
    final e = FakePlayerEngine();
    final states = <PlaybackState>[];
    final events = <PlayerEvent>[];
    e.snapshots.listen((s) => states.add(s.state));
    e.events.listen(events.add);
    e.emit(const PlayerSnapshot(state: PlaybackState.ready));
    expect(e.current.state, PlaybackState.ready);
    e.fail(FailureKind.network, recoverable: true);
    expect(e.current.state, PlaybackState.ready, reason: 'it still tries');
    e.fail(FailureKind.expired, httpStatus: 403);
    expect(e.current.state, PlaybackState.failed);
    e.end();
    e.setTracks(const [
      TrackInfo(ref: TrackRef(TrackType.audio, 'a:0:0'), label: 'Hindi'),
    ]);
    await pumpEventQueue();
    expect(states, [
      PlaybackState.ready,
      PlaybackState.failed,
      PlaybackState.ended,
    ]);
    expect(events, [
      const Failed(
        kind: FailureKind.network,
        message: 'network',
        recoverable: true,
      ),
      const Failed(
        kind: FailureKind.expired,
        message: 'HTTP 403',
        httpStatus: 403,
      ),
      const Ended(),
      TracksChanged(e.tracks),
    ]);
    expect(e.tracks.single.label, 'Hindi');
    await e.open(file, budget: BufferBudget.test);
    expect(e.tracks, isEmpty);
  });

  test('configure and open wait for what a test gives them to do', () async {
    final e = FakePlayerEngine();
    final seen = <String>[];
    e.events.listen((event) => seen.add('${event.runtimeType}'));
    final gate = Completer<void>();
    e.onConfigure = () => gate.future;
    unawaited(
      e.configure(const EngineOptions()).then((_) => seen.add('configured')),
    );
    await pumpEventQueue();
    expect(e.calls, ['configure:auto']);
    expect(seen, isEmpty);
    gate.complete();
    await pumpEventQueue();
    expect(seen, ['configured']);

    e.onOpen = () async {
      expect(e.current.state, PlaybackState.opening);
      e.fail(FailureKind.source);
      await pumpEventQueue();
    };
    await e.open(file, budget: BufferBudget.test);
    seen.add('opened');
    expect(seen, ['configured', 'Failed', 'opened']);
  });

  test('its capabilities can depend on the source, and change', () async {
    const audioOnly = EngineCapabilities(name: 'audio only');
    final e = FakePlayerEngine()..routes[file] = audioOnly;
    final other = LocalSource(Uri.parse('file:///b.mkv'));
    expect(await e.capabilitiesFor(file), audioOnly);
    expect(await e.capabilitiesFor(other), FakePlayerEngine.everything);

    final events = <PlayerEvent>[];
    e.events.listen(events.add);
    e.changeCapabilities(audioOnly);
    expect(e.capabilities, audioOnly);
    await pumpEventQueue();
    expect(events, [const CapabilitiesChanged(audioOnly)]);
  });

  group('the engine of a desktop', () {
    final desktop = FakePlayerEngine.everything.copyWith(
      controlsDrawnByEngine: true,
      ownsWindow: true,
    );

    test('osd and window exist only with their capability', () {
      expect(FakePlayerEngine().osd, isNull);
      expect(FakePlayerEngine().window, isNull);
      final e = FakePlayerEngine(capabilities: desktop);
      expect(e.osd, isA<FakeEngineOsd>());
      expect(e.window, isA<FakeEngineWindow>());
    });

    group('has a window that', () {
      late FakePlayerEngine e;
      late FakeEngineWindow window;

      setUp(() {
        e = FakePlayerEngine(capabilities: desktop);
        window = e.window!;
      });

      test('comes up with the first picture, and stays until hide', () async {
        await e.open(file, budget: BufferBudget.test);
        e.fail(FailureKind.network);
        expect(window.isVisible, isFalse, reason: 'nothing ever played');

        await e.open(file, budget: BufferBudget.test);
        expect(window.isVisible, isFalse);
        e.becomeReady();
        expect(window.isVisible, isTrue);

        await e.open(file, budget: BufferBudget.test);
        expect(window.isVisible, isTrue, reason: 'the next episode');
        await e.stop();
        await pumpEventQueue();
        expect(window.isVisible, isTrue);

        await window.hide();
        expect(window.isVisible, isFalse);
        await e.open(file, budget: BufferBudget.test);
        expect(window.isVisible, isFalse);
      });

      test('stays up when the film ends or fails', () async {
        for (final stopsPlaying in [e.end, () => e.fail(FailureKind.network)]) {
          await e.open(file, budget: BufferBudget.test);
          e.becomeReady();
          stopsPlaying();
          expect(window.isVisible, isTrue);
        }
      });

      test('comes up without a picture when it is told to', () async {
        await window.show();
        expect(window.isVisible, isTrue);
        expect(e.current.state, PlaybackState.idle);
      });

      test('fails what gets ready when it cannot come up', () async {
        final states = <PlaybackState>[];
        final events = <PlayerEvent>[];
        e.snapshots.listen((snapshot) => states.add(snapshot.state));
        e.events.listen(events.add);
        window.canComeUp = false;
        await window.show();
        expect(window.isVisible, isFalse);
        await e.open(file, budget: BufferBudget.test);
        e.becomeReady();
        await pumpEventQueue();
        expect(window.isVisible, isFalse);
        expect(states, [PlaybackState.opening, PlaybackState.failed]);
        expect(events.single, isA<Failed>());
      });

      test('stops what plays when it is hidden, and stays away', () async {
        await e.open(file, budget: BufferBudget.test);
        e.becomeReady();
        // Its snapshot comes when the window has gone, and still says ready.
        final volume = e.setVolume(0.4);
        await window.hide();
        await volume;
        await pumpEventQueue();
        expect(e.current.state, PlaybackState.idle);
        expect(e.current.volume, 0.4);
        expect(window.isVisible, isFalse);
      });

      test('stops what still opens when it is hidden', () async {
        await e.open(file, budget: BufferBudget.test);
        await window.hide();
        await pumpEventQueue();
        expect(e.current.state, PlaybackState.idle);
      });

      test('takes what is open along when it is lost', () async {
        final events = <PlayerEvent>[];
        e.events.listen(events.add);
        window.lose();
        expect(e.current.state, PlaybackState.idle, reason: 'nothing was open');

        const frame = WindowFrame(x: 1, y: 2, width: 640, height: 360);
        await window.place(frame: frame, maximized: true);
        await e.open(file, budget: BufferBudget.test);
        e.becomeReady();
        window.lose();
        expect(window.isVisible, isFalse);
        expect(e.current.state, PlaybackState.failed);
        expect(e.current.clock.playing, isFalse);
        window.lose();
        await pumpEventQueue();
        expect(events.whereType<Failed>(), hasLength(1));

        await e.open(file, budget: BufferBudget.test);
        expect(window.isVisible, isFalse);
        e.becomeReady();
        expect(window.isVisible, isTrue);
        expect(await window.frame(), frame, reason: 'it comes up as it was');
        expect(window.isMaximized, isTrue);
      });

      test('gives the osd its size when it first comes up', () async {
        final size = e.osd!.size;
        await e.open(file, budget: BufferBudget.test);
        expect(size.value, Size.zero);
        e.becomeReady();
        expect(size.value, const Size(1920, 1080));
        e.osd!.resize(const Size(1280, 720));
        await window.hide();
        await window.show();
        expect(size.value, const Size(1280, 720));
      });

      test('goes with its engine, and does nothing any more', () async {
        await window.show();
        await e.dispose();
        expect(window.isVisible, isFalse);
        await window.place(fullscreen: true, maximized: true, title: 'Late');
        await window.show();
        await window.focus();
        await window.minimize();
        await window.setFullscreen(true);
        await window.setMaximized(true);
        await window.setStayOnTop(true);
        await window.beginDrag();
        await window.hide();
        expect(window.calls, ['show']);
        expect(window.isVisible, isFalse);
        expect([window.isFullscreen, window.isMaximized], [false, false]);
        expect(await window.frame(), isNull);

        final osd = e.osd!;
        await osd.draw(1, 'Late');
        await osd.setTextInput(true);
        await osd.setPointerAutoHide(null);
        expect(osd.layers, isEmpty);
        expect(osd.calls, isEmpty);
      });
    });

    test(
      'a hidden window keeps what it is told for when it comes up',
      () async {
        final window = FakeEngineWindow();
        const frame = WindowFrame(x: 1, y: 2, width: 640, height: 360);
        await window.place(frame: frame, fullscreen: true);
        await window.place(maximized: true);
        expect([window.isFullscreen, window.isMaximized], [true, true]);
        expect(await window.frame(), isNull, reason: 'it is nowhere yet');
        await window.show();
        expect(await window.frame(), frame);
        await window.hide();
        expect(await window.frame(), isNull);
        await window.setFullscreen(false);
        await window.show();
        expect([window.isFullscreen, window.isMaximized], [false, true]);
        expect(await window.frame(), frame, reason: 'it comes up as it was');
      },
    );

    test('a minimised window counts as up, and focus brings it back', () async {
      final window = FakeEngineWindow();
      const frame = WindowFrame(x: 1, y: 2, width: 640, height: 360);
      await window.place(frame: frame);
      await window.minimize();
      await window.show();
      expect(await window.frame(), frame, reason: 'it was hidden before');
      await window.minimize();
      expect(window.isVisible, isTrue);
      expect(await window.frame(), isNull);
      await window.show();
      expect(await window.frame(), isNull, reason: 'it is up already');
      await window.focus();
      expect(await window.frame(), frame);
      await window.minimize();
      await window.hide();
      await window.show();
      expect(await window.frame(), frame, reason: 'never minimised');
    });

    test('a window that fills the screen says where it goes back to', () async {
      final window = FakeEngineWindow();
      const frame = WindowFrame(x: 1, y: 2, width: 640, height: 360);
      await window.place(frame: frame);
      await window.show();
      await window.setFullscreen(true);
      expect(await window.frame(), frame);
      await window.setMaximized(true);
      expect(await window.frame(), frame);
      window.tellsFrame = false;
      expect(await window.frame(), isNull, reason: 'as on Linux');
    });

    test('the window records its calls and tells of its changes', () async {
      final window = FakeEngineWindow();
      final events = <EngineWindowEvent>[];
      window.events.listen(events.add);
      const frame = WindowFrame(x: 1, y: 2, width: 640, height: 360);
      await window.place(
        frame: frame,
        fullscreen: true,
        maximized: false,
        title: 'Episode 1',
      );
      await window.show();
      await window.place(title: 'Episode 2');
      expect(window.isFullscreen, isTrue);
      await window.setFullscreen(false);
      await window.setMaximized(true);
      await window.setMaximized(true);
      await window.setStayOnTop(true);
      await window.beginDrag();
      await window.minimize();
      await window.focus();
      await window.hide();
      expect(window.calls, [
        'place:frame=1,2,640x360:fullscreen=true:maximized=false'
            ':title=Episode 1',
        'show',
        'place:title=Episode 2',
        'fullscreen:false',
        'maximized:true',
        'maximized:true',
        'stay-on-top:true',
        'drag',
        'minimize',
        'focus',
        'hide',
      ]);

      // What the viewer does, and the system.
      await window.show();
      window
        ..change(fullscreen: true)
        ..change(fullscreen: false, maximized: false)
        ..requestClose()
        ..lose();
      expect([window.isFullscreen, window.isMaximized], [false, false]);
      expect(window.isVisible, isFalse);
      await pumpEventQueue();
      expect(events, const [
        WindowFullscreenChanged(true),
        WindowFullscreenChanged(false),
        WindowMaximizedChanged(true),
        WindowFullscreenChanged(true),
        WindowFullscreenChanged(false),
        WindowMaximizedChanged(false),
        WindowCloseRequested(),
        WindowLost(),
      ]);
    });

    test('the osd keeps its layers and replays input', () async {
      final osd = FakeEngineOsd();
      final inputs = <OsdInput>[];
      osd.input.listen(inputs.add);
      await osd.draw(1, r'{\an7}Hello');
      await osd.draw(2, r'{\an7}Bye');
      await osd.draw(1, '');
      expect(osd.layers, {2: r'{\an7}Bye'});
      osd
        ..press('SPACE', text: ' ')
        ..down('MBTN_LEFT')
        ..up('MBTN_LEFT')
        ..paste('Hindi')
        ..move(10, 20)
        ..leave()
        ..resize(const Size(1280, 720))
        ..rescale(1.5);
      await osd.setTextInput(true);
      await osd.setPointerAutoHide(const Duration(seconds: 3));
      await osd.setPointerAutoHide(null);
      await osd.setPictureInsets(rightFraction: 0.25);
      await osd.setPictureInsets();
      await pumpEventQueue();
      expect(inputs, const [
        OsdKey('SPACE', OsdKeyPhase.down, text: ' '),
        OsdKey('SPACE', OsdKeyPhase.up),
        OsdKey('MBTN_LEFT', OsdKeyPhase.down),
        OsdKey('MBTN_LEFT', OsdKeyPhase.up),
        OsdPaste('Hindi'),
        OsdPointerMove(10, 20),
        OsdPointerLeave(),
      ]);
      expect(osd.size.value, const Size(1280, 720));
      expect(osd.scale.value, 1.5);
      expect(osd.calls, [
        ...['text-input:true', 'pointer:3000', 'pointer:never'],
        ...['picture:0.0:0.25', 'picture:0.0:0.0'],
      ]);
    });
  });

  test('after dispose every call fails and the streams are closed', () async {
    final e = FakePlayerEngine();
    var done = 0;
    e.snapshots.listen((_) {}, onDone: () => done++);
    e.events.listen((_) {}, onDone: () => done++);
    await e.dispose();
    await pumpEventQueue();
    expect(e.isDisposed, isTrue);
    expect(done, 2);
    expect(e.play, throwsStateError);
    expect(() => e.capabilitiesFor(file), throwsStateError);
    expect(e.dispose, throwsStateError);
  });

  testWidgets('the surface is a keyed empty box', (tester) async {
    await tester.pumpWidget(Builder(builder: FakePlayerEngine().buildSurface));
    expect(find.byKey(FakePlayerEngine.surfaceKey), findsOneWidget);
  });
}
