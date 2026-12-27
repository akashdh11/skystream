@Timeout(Duration(minutes: 2))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../ffi/real_mpv.dart';
import '../osd_host/inputs.dart';
import '../window/fake_win32_window.dart' show FakeWin32Window;

// The whole engine on a real mpv, which shows and plays nothing.
void main() {
  test(
    'the window comes with the film, tells of keys, goes and comes back',
    skip: skipWithoutLibmpv,
    () async {
      final server = await serve({'/film.y4m': filmOf(seconds: 60)});
      late MpvClient client;
      final engine = MpvPlayerEngine(
        MpvEngineConfig(
          // To the engine this is a Linux, or it would have no window.
          host: const MpvHostInfo(
            platform: MpvPlatform.linux,
            programFolder: '/app',
          ),
          clientFactory: (options) async =>
              client = await startMpv({...options, 'vo': 'null', 'ao': 'null'}),
        ),
      );
      final window = engine.window!;
      final heard = <(PlaybackState, bool)>[];
      final inputs = <String>[];
      final windowEvents = <EngineWindowEvent>[];
      engine.snapshots.listen(
        (now) => heard.add((now.state, window.isVisible)),
      );
      engine.osd!.input.listen((input) => inputs.add(words(input)));
      window.events.listen(windowEvents.add);

      Future<void> play() async {
        await engine.open(
          RemoteSource(
            uri: server.resolve('/film.y4m'),
            mediaType: MediaType.progressive,
          ),
          budget: BufferBudget.test,
        );
        await waitUntil(
          'it plays',
          () => engine.current.state == PlaybackState.ready,
        );
      }

      await window.place(title: 'A film');
      expect(window.isVisible, isFalse);
      // This one takes five seconds more: only an output that draws tells how big
      // the window is.
      await play();
      expect(heard, contains((PlaybackState.ready, true)));
      expect(heard, isNot(contains((PlaybackState.ready, false))));
      expect(await client.getProperty('force-window'), 'immediate');
      await engine.osd!.draw(1, 'the title');
      await client.command(['keypress', 'RIGHT']);
      await waitUntil('the key is told', () => inputs.length == 2);
      expect(inputs, ['down RIGHT', 'up RIGHT']);

      await window.hide();
      expect(window.isVisible, isFalse);
      expect(engine.current.state, PlaybackState.idle);
      expect(await client.getProperty('vo-configured'), isFalse);
      await play();
      expect(window.isVisible, isTrue);
      await engine.stop();
      expect(window.isVisible, isTrue);
      expect(await client.getProperty('vo-configured'), isTrue);
      expect(windowEvents, isEmpty);
      await engine.dispose();
      expect(client.isAlive, isFalse);
    },
  );

  // Windows' media controls do to mpv what these commands do.
  test(
    "a press in mpv's own media controls is told, and moves no film",
    skip: skipWithoutLibmpv,
    () async {
      final server = await serve({'/film.y4m': filmOf(seconds: 60)});
      late MpvClient client;
      final engine = MpvPlayerEngine.onWindows(
        MpvEngineConfig(
          host: const MpvHostInfo(
            platform: MpvPlatform.windows,
            programFolder: '/app',
          ),
          clientFactory: (options) async =>
              client = await startMpv({...options, 'vo': 'null', 'ao': 'null'}),
        ),
        win32: FakeWin32Window(),
        keyboard: german,
      );
      final commands = <RemoteCommand>[];
      final states = <PlaybackState>[];
      engine.events.listen((event) {
        if (event is RemoteCommand) commands.add(event);
      });
      engine.snapshots.listen((now) => states.add(now.state));
      double position() => engine.current.clock.now.inMicroseconds / 1e6;
      Future<void> until(PlaybackState state) =>
          waitUntil('it is ${state.name}', () => engine.current.state == state);

      /// Presses it past the engine, and waits for what the app hears.
      Future<RemoteCommand> press(List<Object?> command) async {
        commands.clear();
        await client.command(command);
        await waitUntil('it is told of $command', () => commands.isNotEmpty);
        return commands.single;
      }

      await engine.open(
        RemoteSource(
          uri: server.resolve('/film.y4m'),
          mediaType: MediaType.progressive,
        ),
        start: const Duration(seconds: 20),
        budget: BufferBudget.test,
        metadata: const MediaMetadata(
          title: 'Episode 2',
          hasNext: true,
          hasPrevious: true,
        ),
      );
      await until(PlaybackState.ready);
      expect(await client.getProperty('media-title'), 'Episode 2');
      expect(await client.getProperty('chapters'), 2);
      await engine.pause();
      await engine.seekTo(const Duration(seconds: 30));
      await until(PlaybackState.ready);
      await engine.play();
      await waitUntil('it plays', () => position() > 30.5);
      expect(commands, isEmpty);

      final before = position();
      expect(
        await press(['add', 'chapter', 1]),
        const RemoteCommand(RemoteAction.next),
      );
      await until(PlaybackState.ready);
      expect(position(), closeTo(before, 1.5));
      expect(
        await press(['add', 'chapter', -1]),
        const RemoteCommand(RemoteAction.previous),
      );
      await until(PlaybackState.ready);
      expect(position(), closeTo(before, 3));
      expect(states, isNot(contains(PlaybackState.ended)));

      expect(
        await press(['cycle', 'pause']),
        const RemoteCommand(RemoteAction.pause, handled: true),
      );
      expect(engine.current.paused, isTrue);
      // Sooner it would pass for the engine's own way back.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final slid = await press(['seek', 50, 'absolute+exact']);
      expect((slid.action, slid.handled), (RemoteAction.seekTo, true));
      await until(PlaybackState.ready);
      expect(position(), closeTo(50, 0.2));
      expect(
        await press(['cycle', 'pause']),
        const RemoteCommand(RemoteAction.play, handled: true),
      );
      expect(
        await press(['stop']),
        const RemoteCommand(RemoteAction.stop, handled: true),
      );
      expect(engine.current.state, PlaybackState.idle);
      await engine.dispose();
    },
  );

  group('on a real mpv', skip: skipWithoutLibmpv, () {
    late MpvPlayerEngine engine;
    late Uri server;
    final told = <Object>[];

    setUp(() async {
      server = await serve({'/film.y4m': filmOf(seconds: 60)});
      engine = MpvPlayerEngine(
        MpvEngineConfig(
          clientFactory: (options) =>
              startMpv({...options, 'vo': 'null', 'ao': 'null'}),
        ),
      );
      told.clear();
      engine.snapshots.listen(told.add);
      engine.events.listen(told.add);
    });

    Future<void> open(String path, {Duration? start, bool autoPlay = true}) =>
        engine.open(
          RemoteSource(
            uri: server.resolve(path),
            mediaType: MediaType.progressive,
          ),
          start: start,
          autoPlay: autoPlay,
          budget: BufferBudget.test,
        );

    double position() => engine.current.clock.now.inMicroseconds / 1e6;

    Future<void> until(PlaybackState state) =>
        waitUntil('it is ${state.name}', () => engine.current.state == state);

    Iterable<PlaybackState> states() =>
        told.whereType<PlayerSnapshot>().map((it) => it.state);

    test(
      'a film opens at its start, plays, and goes where it is told',
      () async {
        await open('/film.y4m', start: const Duration(seconds: 20));
        expect(position(), 20);
        await until(PlaybackState.ready);
        expect(position(), closeTo(20, 1));
        expect(engine.current.duration.inSeconds, 60);
        expect(engine.current.isSeekable, isTrue);
        expect(engine.current.isLive, isFalse);
        expect(engine.current.videoWidth, 64);
        expect(told, contains(const VideoSizeChanged(64, 36)));
        await waitUntil('the clock runs', () => engine.current.clock.playing);
        await waitUntil('it has played on', () => position() > 21.5);

        await engine.pause();
        await waitUntil('it is paused', () => engine.current.paused);
        final sought = engine.seekTo(const Duration(seconds: 40));
        expect(engine.current.state, PlaybackState.buffering);
        expect(position(), 40);
        await sought;
        await until(PlaybackState.ready);
        expect(position(), closeTo(40, 0.1));
        expect(engine.current.paused, isTrue);
        await engine.dispose();
      },
    );

    test('a film that is opened again never says it opens', () async {
      await open('/film.y4m', autoPlay: false);
      await until(PlaybackState.ready);
      told.clear();
      await engine.playback.reopen(const Duration(seconds: 30));
      await until(PlaybackState.ready);
      expect(position(), closeTo(30, 0.1));
      expect(engine.current.paused, isTrue);
      expect(states(), isNot(contains(PlaybackState.opening)));
      for (final snapshot in told.whereType<PlayerSnapshot>()) {
        expect(snapshot.duration.inSeconds, 60);
      }
      await engine.dispose();
    });

    test('a film ends once, and a seek leads back into it', () async {
      await open('/film.y4m', start: const Duration(seconds: 58));
      await until(PlaybackState.ended);
      expect(position(), closeTo(60, 0.1));
      await engine.seekTo(const Duration(seconds: 5));
      await until(PlaybackState.ready);
      expect(position(), closeTo(5, 0.5));
      await waitUntil('it has played on', () => position() > 6);
      expect(told.whereType<Ended>(), hasLength(1));

      await engine.stop();
      expect(engine.current.state, PlaybackState.idle);
      await engine.dispose();
    });

    test('a film that is missing fails, and the next one plays', () async {
      await open('/missing.y4m');
      await until(PlaybackState.failed);
      expect(told.whereType<Failed>().single.kind, FailureKind.network);
      expect(
        told.whereType<Failed>().single.message,
        isNot(contains('${server.port}')),
      );
      await open('/film.y4m');
      await until(PlaybackState.ready);
      expect(told.whereType<Failed>(), hasLength(1));
      await engine.dispose();
    });

    test('a step ends for play, and one back never seems to wait', () async {
      await open('/film.y4m', autoPlay: false);
      await until(PlaybackState.ready);
      for (var i = 0; i < 5; i++) {
        engine.frameStep().ignore();
        await engine.play();
        final before = position();
        await waitUntil('it plays on', () => position() > before + 0.5);
        await engine.pause();
        await waitUntil('it is paused', () => engine.current.paused);
      }

      told.clear();
      for (var i = 0; i < 5; i++) {
        final before = position();
        await engine.frameStep(backward: true);
        await waitUntil('it went back', () => position() < before);
      }
      expect(states(), everyElement(PlaybackState.ready));
      await engine.dispose();
    });

    test('of many quick calls the last ones count', () async {
      await open('/film.y4m');
      await until(PlaybackState.ready);
      for (var second = 10; second < 50; second += 2) {
        engine.seekTo(Duration(seconds: second)).ignore();
      }
      engine.pause().ignore();
      await engine.setRate(2);
      await until(PlaybackState.ready);
      expect(position(), closeTo(48, 0.1));
      await waitUntil('it is paused', () => engine.current.paused);
      expect(engine.current.clock.rate, 2);

      for (var i = 0; i < 6; i++) {
        engine.playback.reopen(Duration(seconds: 10 + i)).ignore();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await until(PlaybackState.ready);
      expect(position(), closeTo(15, 0.1));
      expect(told.whereType<Failed>(), isEmpty);
      await engine.dispose();
    });
  });
}

/// Serves [files] on this computer, as a server of films does: in parts.
Future<Uri> serve(Map<String, Uint8List> files) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final response = request.response;
    final file = files[request.uri.path];
    if (file == null) {
      response.statusCode = HttpStatus.notFound;
      return response.close().ignore();
    }
    final range = RegExp(r'^bytes=(\d+)-(\d*)$')
        .firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
    final from = int.parse(range?[1] ?? '0');
    final last = int.tryParse(range?[2] ?? '') ?? file.length - 1;
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (range != null) {
      response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $from-$last/${file.length}',
        );
    }
    response
      ..contentLength = last + 1 - from
      ..add(Uint8List.sublistView(file, from, last + 1));
    response.close().ignore();
  });
  return Uri.parse('http://127.0.0.1:${server.port}');
}

/// A film of grey pictures, 25 a second, in the plainest form there is (Y4M).
Uint8List filmOf({required int seconds}) {
  const width = 64;
  const height = 36;
  final picture = [
    ...'FRAME\n'.codeUnits,
    ...List.filled(width * height * 3 ~/ 2, 128),
  ];
  final film = BytesBuilder()
    ..add('YUV4MPEG2 W$width H$height F25:1 Ip A1:1 C420jpeg\n'.codeUnits);
  for (var i = 0; i < seconds * 25; i++) {
    film.add(picture);
  }
  return film.takeBytes();
}
