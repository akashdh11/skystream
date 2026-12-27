import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// Neither mpv nor FFmpeg gives up on a server that takes a call over RTMP or
/// RTSP and then says nothing. The engine has to, in real time.
void main() {
  group('on a real mpv, a server', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_silent');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    test(
      'that takes the call and never answers costs half a minute, and nothing '
      'when another film is opened',
      timeout: inRealTime,
      () async {
        final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final calls = <Socket>[];
        silent.listen(calls.add);
        addTearDown(silent.close);
        String at(String scheme) =>
            '$scheme://127.0.0.1:${silent.port}/live/channel';
        await Future.wait([
          for (final scheme in ['rtmp', 'rtsp']) ...[
            () async {
              final it = await evening(films);
              await it.open(at(scheme));
              await it.until('it has failed', () => it.isOver);
              expect(it.clock.elapsed.inSeconds, inInclusiveRange(29, 34));
              expect(it.told.single.kind, FailureKind.network);
              expect(it.told.single.recoverable, isFalse);
            }(),
            () async {
              final it = await evening(films);
              await it.open(at(scheme));
              await Future<void>.delayed(const Duration(seconds: 3));
              await it.open('/film.mp4');
              await it.until('it plays', () => it.position > 1, atMost: 8);
              expect(it.told, isEmpty, reason: '$scheme $it');
            }(),
          ],
        ]);
        expect(calls.length, greaterThanOrEqualTo(4));
      },
    );

    test(
      'that falls silent in the middle over RTMP costs a minute with a standing '
      'picture',
      timeout: inRealTime,
      () async {
        final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final address = 'rtmp://127.0.0.1:${free.port}/live/channel';
        await free.close();
        final server = await Process.start('ffmpeg', [
          ...['-nostdin', '-loglevel', 'error', '-re', '-i', 'film.mp4'],
          ...['-c', 'copy', '-f', 'flv', '-listen', '1', address],
        ], workingDirectory: films.path);
        unawaited(server.stdout.drain<void>());
        unawaited(server.stderr.drain<void>());
        addTearDown(() => server.kill(ProcessSignal.sigkill));
        await Future<void>.delayed(const Duration(seconds: 1));
        final it = await evening(films);
        await it.open(address, isLive: true);
        await it.until('it plays', () => it.position > 5);
        server.kill(ProcessSignal.sigstop);
        await it.until('it is told', () => it.told.isNotEmpty);
        expect(it.told.single.recoverable, isTrue, reason: '$it');
        await it.until('it is over', () => it.isOver, atMost: 90);
        expect(it.told.last.kind, FailureKind.network, reason: '$it');
        expect(it.told.last.recoverable, isFalse, reason: '$it');
        expect(it.stoodFor, closeTo(60, 3), reason: '$it');
      },
    );
  });
}
