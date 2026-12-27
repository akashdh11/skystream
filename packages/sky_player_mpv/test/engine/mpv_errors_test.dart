import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/client/mpv_error.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/engine/mpv_errors.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// A line as the probe wrote it down: `[prefix] level: text`.
MpvLogMessage line(String written) {
  final parts = RegExp(r'^\[([^\]]+)\] (\w+): (.*)$').firstMatch(written)!;
  return MpvLogMessage(prefix: parts[1]!, level: parts[2]!, text: parts[3]!);
}

void main() {
  group('a line', () {
    // Word for word what mpv 0.42 says. In some only the status is another.
    const said = {
      '[curl] error: HTTP error 403': MpvSign.refused,
      '[curl] error: HTTP error 404': MpvSign.refused,
      '[curl] error: HTTP error 410': MpvSign.refused,
      '[curl] error: HTTP error 401': MpvSign.refused,
      '[curl] error: error: Number of redirects hit maximum amount':
          MpvSign.refused,
      '[curl] error: HTTP error 408': MpvSign.lost,
      '[curl] error: HTTP error 425': MpvSign.lost,
      '[curl] error: HTTP error 429': MpvSign.lost,
      '[curl] error: HTTP error 500': MpvSign.lost,
      '[curl] error: HTTP error 503': MpvSign.lost,
      '[curl] error: error: Could not connect to server': MpvSign.lost,
      '[curl] error: error: Could not resolve hostname': MpvSign.lost,
      '[curl] error: error: Timeout was reached': MpvSign.lost,
      '[curl] error: error: SSL peer certificate or SSH remote key was not OK':
          MpvSign.lost,
      '[curl] error: --tls-verify=no.': MpvSign.lost,
      '[curl] warn: Failure when receiving data from the peer, retrying (#1) from 19316736':
          MpvSign.lostButTriesAgain,
      '[curl] warn: Could not connect to server, retrying (#5) from 19316736':
          MpvSign.lostButTriesAgain,
      '[curl] warn: Lost the server (Could not connect to server), waiting for it':
          MpvSign.lostAndWaits,
      '[curl] warn: Lost the server (HTTP error 503), waiting for it':
          MpvSign.lostAndWaits,
      '[curl] warn: Lost the server (HTTP error 403), waiting for it':
          MpvSign.lostAndWaits,
      '[curl] warn: The server refuses everything (HTTP error 403), waiting for it':
          MpvSign.refusesAll,
      '[curl] error: transfer failed: Could not connect to server':
          MpvSign.lostAndLeftOut,
      '[curl] error: transfer failed: Transferred a partial file':
          MpvSign.lostAndLeftOut,
      '[curl] warn: Transferred a partial file, retrying (#1) from 1638400':
          MpvSign.triesAgain,
      '[curl] warn: Going on over a new connection': MpvSign.goesOnAnew,
      '[curl] warn: The server sends the file in parts, too':
          MpvSign.sendsParts,
      '[curl] warn: The server sends the file only as a whole':
          MpvSign.sendsNoParts,
      '[curl] warn: The server is back after 12.3 s': MpvSign.isBack,
      '[curl] warn: Gave up on the server after 20.1 s': MpvSign.givenUp,
      '[curl] warn: Gave up on a single segment after 20.1 s':
          MpvSign.partGivenUp,
      '[stream] error: Failed to open http://127.0.0.1:18984/hls/master.m3u8.':
          MpvSign.notOpened,
      '[ffmpeg/demuxer] warn: hls: Failed to open segment 0 of playlist 0':
          MpvSign.partFailed,
      '[ffmpeg/demuxer] error: hls: Unable to open key file http://127.0.0.1:18984/aes/k.bin, Input/output error':
          MpvSign.partFailed,
      '[ffmpeg/demuxer] warn: hls: Segment 5 of playlist 4 failed too many times, skipping':
          MpvSign.partLeftOut,
      '[ffmpeg/demuxer] warn: hls: skipping 4 segments ahead, expired from playlists':
          MpvSign.partLeftOut,
      '[ffmpeg/demuxer] warn: dash: Failed to open fragment of playlist':
          MpvSign.partLeftOut,
      '[ffmpeg/demuxer] warn: dash: Failed to open an initialization section':
          MpvSign.partLeftOut,
      '[ffmpeg/demuxer] warn: hls: Failed to open an initialization section in playlist 0':
          MpvSign.partLeftOut,
      '[ffmpeg/demuxer] warn: hls: Failed to reload playlist 0':
          MpvSign.restLeftOut,
      '[ffmpeg/demuxer] error: mov,mp4,m4a,3gp,3g2,mj2: stream 1, offset 0x127014d: partial file':
          MpvSign.restLeftOut,
      '[ffmpeg/demuxer] error: matroska,webm: File ended prematurely at pos. 4096 (0x1000)':
          MpvSign.restLeftOut,
      '[ffmpeg/demuxer] error: matroska,webm: Read error at pos. 4096 (0x1000)':
          MpvSign.restLeftOut,
      '[ad] error: Error decoding audio.': MpvSign.undecoded,
      '[vd] warn: Error while decoding frame!': MpvSign.undecoded,
      '[vd] warn: Error while decoding frame (hardware decoding)!':
          MpvSign.undecoded,
      "[vd] error: Failed to initialize a decoder for codec 'evc'.":
          MpvSign.noDecoder,
      "[ad] error: Failed to initialize a decoder for codec 'mpegh_3d_audio'.":
          MpvSign.noDecoder,
      '[cplayer] warn: Invalid video timestamp: 17.958333 -> 24.000000':
          MpvSign.leap,
      '[ffmpeg/demuxer] warn: hls: Media sequence changed unexpectedly: 10003 -> 4':
          MpvSign.newEncoder,
      "[ffmpeg/demuxer] error: hls: Error when loading first segment 'http://127.0.0.1:8099/seg/0.ts'":
          MpvSign.emptyStream,
      '[ffmpeg/demuxer] error: dash: Error when loading first fragment of playlist':
          MpvSign.emptyStream,
    };
    for (final MapEntry(key: written, value: sign) in said.entries) {
      test('"$written" means ${sign.name}', () {
        expect(signOf(line(written)), sign);
      });
    }

    test('that says nothing of the source means nothing', () {
      for (final written in [
        // The echo of a status that was told already: every missing segment
        // would look like a dead connection.
        '[curl] error: transfer failed: Failed writing received data to disk/application',
        // The subtitles. The film's own segments have a number.
        '[ffmpeg/demuxer] warn: hls: Failed to open segment of playlist 2',
        '[ffmpeg/demuxer] warn: hls: Packet corrupt (stream = 4, dts = 2012250).',
        // Once curl can't start, this comes at each request, and FFmpeg's own
        // network takes over.
        '[curl] error: libcurl failed (Out of memory), falling back to lavf',
        '[curl] warn: libcurl failed (Out of memory), falling back to lavf',
        '[ffmpeg/video] error: h264: hardware accelerator failed to decode picture',
        '[lavf] error: avformat_open_input() failed',
        '[cplayer] error: Failed to recognize file format.',
        '[ad] warn: Invalid audio PTS: 28.000000 -> 39992.053333',
        '[curl] info: HTTP error 404',
        // Cuts in a playlist: the time stands still or steps back, and nothing
        // is missing.
        '[cplayer] warn: Invalid video timestamp: 107.941333 -> 107.941333',
        '[cplayer] warn: Invalid video timestamp: 19.981333 -> 19.941333',
        "[file] error: Cannot open file '/no/such/film.mp4': No such file or directory",
        '[stream] error: No protocol handler found to open URL foo://127.0.0.1/film',
      ]) {
        expect(signOf(line(written)), isNull, reason: written);
      }
    });

    test('of trouble says the same once it is noted', () {
      const troubles = {
        MpvSign.refused,
        MpvSign.lost,
        MpvSign.lostButTriesAgain,
        MpvSign.lostAndWaits,
        MpvSign.lostAndLeftOut,
      };
      for (final MapEntry(key: written, value: sign) in said.entries) {
        if (!troubles.contains(sign)) continue;
        expect(
          MpvTrouble(line(written).text).isRefusal,
          // One that refuses may be waited for.
          sign == MpvSign.refused || written.contains('error 403'),
          reason: written,
        );
      }
      expect(const MpvTrouble('HTTP error 403').status, 403);
      expect(const MpvTrouble('HTTP error 503').status, 503);
      expect(
        const MpvTrouble('error: Number of redirects hit maximum amount')
            .toFailure(),
        const Failed(
          kind: FailureKind.network,
          message: 'error: Number of redirects hit maximum amount',
          httpStatus: 302,
        ),
      );
      expect(
        const MpvTrouble('error: Could not connect to server').status,
        isNull,
      );
    });

    test('of a server that mpv waits for names what was wrong with it', () {
      expect(
        const MpvTrouble('Lost the server (HTTP error 503), waiting for it')
            .toFailure(recoverable: true),
        const Failed(
          kind: FailureKind.network,
          message: 'HTTP error 503',
          recoverable: true,
          httpStatus: 503,
        ),
      );
      expect(
        const MpvTrouble(
          'Lost the server (Timeout was reached), waiting for it',
        ).toFailure().message,
        'Timeout was reached',
      );
      expect(
        const MpvTrouble(
          'The server refuses everything (HTTP error 403), waiting for it',
        ).toFailure(),
        const Failed(
          kind: FailureKind.expired,
          message: 'HTTP error 403',
          recoverable: false,
          httpStatus: 403,
        ),
      );
    });

    test('about a leap says from when to when', () {
      expect(leapIn('Invalid video timestamp: 17.958333 -> 24.000000'), (
        from: const Duration(microseconds: 17958333),
        to: const Duration(seconds: 24),
      ));
      // Made up, for a film with 23.976 pictures a second: not a microsecond
      // is lost on the way.
      expect(leapIn('Invalid video timestamp: 4.004000 -> 12.012000'), (
        from: const Duration(milliseconds: 4004),
        to: const Duration(milliseconds: 12012),
      ));
      expect(leapIn('Invalid video timestamp: '), isNull);
      expect(leapIn('Invalid video timestamp: 17.958333'), isNull);
      expect(leapIn('Invalid audio PTS: 28.000000 -> 44.000000'), isNull);
    });
  });

  group('an end with an error', () {
    const expired = MpvTrouble('HTTP error 403');
    const refused = MpvTrouble('HTTP error 404');
    const lost = MpvTrouble('error: Could not connect to server');

    test('is an expired link behind a 403 or a 410', () {
      for (final error in [MpvError.loadingFailed, MpvError.unknownFormat]) {
        expect(
          failureOfEnd(error, trouble: expired),
          const Failed(
            kind: FailureKind.expired,
            message: 'HTTP error 403',
            httpStatus: 403,
          ),
        );
      }
      const gone = MpvTrouble('HTTP error 410');
      expect(
        failureOfEnd(MpvError.loadingFailed, trouble: gone)!.kind,
        FailureKind.expired,
      );
    });

    test(
      'is a network failure behind any other status or a lost connection',
      () {
        for (final error in [MpvError.loadingFailed, MpvError.unknownFormat]) {
          expect(
            failureOfEnd(error, trouble: refused),
            const Failed(
              kind: FailureKind.network,
              message: 'HTTP error 404',
              httpStatus: 404,
            ),
          );
          expect(
            failureOfEnd(error, trouble: const MpvTrouble('HTTP error 503')),
            const Failed(
              kind: FailureKind.network,
              message: 'HTTP error 503',
              httpStatus: 503,
            ),
          );
          expect(
            failureOfEnd(error, trouble: lost),
            const Failed(
              kind: FailureKind.network,
              message: 'error: Could not connect to server',
            ),
          );
        }
      },
    );

    test('without a line is the network for an address, the source for a file here', () {
      expect(
        failureOfEnd(MpvError.loadingFailed),
        const Failed(kind: FailureKind.network, message: 'loading failed'),
      );
      expect(
        failureOfEnd(MpvError.loadingFailed, isLocal: true),
        const Failed(kind: FailureKind.source, message: 'loading failed'),
      );
    });

    test('is the source for a format nobody knows', () {
      expect(
        failureOfEnd(MpvError.unknownFormat),
        const Failed(
          kind: FailureKind.source,
          message: 'unrecognized file format',
        ),
      );
    });

    test('is no failure yet when it may be a plain list of films', () {
      expect(
        failureOfEnd(MpvError.unknownFormat, openedAsStream: true),
        isNull,
      );
      // Not behind refused segments: those are why FFmpeg gave up.
      expect(
        failureOfEnd(
          MpvError.unknownFormat,
          trouble: expired,
          openedAsStream: true,
        )!.kind,
        FailureKind.expired,
      );
      // Nor when FFmpeg found the segments, and a web page in each: all six
      // hundred would be asked for once more.
      expect(
        failureOfEnd(
          MpvError.unknownFormat,
          openedAsStream: true,
          isEmptyStream: true,
        )!.kind,
        FailureKind.source,
      );
    });

    test(
      'with nothing to play is the decoder, else the keys, else the source',
      () {
        const said = "Failed to initialize a decoder for codec 'evc'.";
        expect(
          failureOfEnd(MpvError.nothingToPlay, noDecoder: said, hasKeys: true),
          const Failed(kind: FailureKind.decoder, message: said),
        );
        expect(
          failureOfEnd(MpvError.nothingToPlay, hasKeys: true)!.kind,
          FailureKind.drm,
        );
        expect(failureOfEnd(MpvError.nothingToPlay)!.kind, FailureKind.source);
      },
    );

    test('that is not about loading is not blamed on the server', () {
      // The server may have refused something else: a subtitle, or one quality.
      const said = "Failed to initialize a decoder for codec 'evc'.";
      expect(
        failureOfEnd(MpvError.nothingToPlay, trouble: refused, noDecoder: said),
        const Failed(kind: FailureKind.decoder, message: said),
      );
      expect(
        failureOfEnd(MpvError.unsupported, trouble: refused)!.kind,
        FailureKind.unsupported,
      );
    });

    test('of another kind is unsupported or unknown', () {
      FailureKind kindOf(int error) => failureOfEnd(error)!.kind;
      expect(kindOf(MpvError.unsupported), FailureKind.unsupported);
      expect(kindOf(MpvError.aoInitFailed), FailureKind.unknown);
      expect(kindOf(MpvError.voInitFailed), FailureKind.unknown);
      expect(kindOf(MpvError.generic), FailureKind.unknown);
    });
  });

  test('a lost connection that is tried again says so', () {
    expect(
      const MpvTrouble('error: Could not connect to server')
          .toFailure(recoverable: true),
      const Failed(
        kind: FailureKind.network,
        message: 'error: Could not connect to server',
        recoverable: true,
      ),
    );
  });

  test('a text holds no address and is at most 300 characters long', () {
    const said =
        'Unable to open key file http://127.0.0.1:18984/aes/k.bin?t=1, '
        'Input/output error';
    expect(
      failureText(said),
      'Unable to open key file http://… Input/output error',
    );
    expect(failureText('x' * 300), hasLength(300));
    expect(failureText('x' * 301), hasLength(300));
    // An address can be longer than that. What stands behind it is the reason.
    expect(
      failureText('No way to http://127.0.0.1/${'a' * 400} from here'),
      'No way to http://… from here',
    );
    expect(
      const MpvTrouble('error: no way to http://127.0.0.1/a')
          .toFailure()
          .message,
      'error: no way to http://…',
    );
    expect(
      failureOfEnd(
        MpvError.nothingToPlay,
        noDecoder: 'No decoder for http://127.0.0.1/a',
      )!.message,
      'No decoder for http://…',
    );
  });
}
