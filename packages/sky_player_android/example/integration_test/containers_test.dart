import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// More than the tests' one second: with less than two ahead, the engine can't
/// tell a decoder that is broken from one that waits for more. Android 9's
/// emulator has one that falls silent now and then.
const _tenSeconds = BufferBudget(
  maxBytes: 16 << 20,
  minBuffer: Duration(seconds: 10),
  maxBuffer: Duration(seconds: 10),
  startBuffer: _second,
  afterRebuffer: _second,
  backBuffer: Duration.zero,
  diskCacheBytes: 0,
);

/// What people have beside MP4 and Matroska, one short film of each (`tool/qoe/README.md`). Which decoder plays it is the
/// device's business: here it is about who reads the file.
const _films = [
  'film.mov',
  'film.3gp',
  'fragments.mp4',
  'indexed.mp4',
  'film.flv',
  'noindex.flv',
  'vp9_opus.webm',
  'vp8_vorbis.webm',
  'stream.mp4',
  'ac3.m2ts',
  'dts.m2ts',
  'disc.m2ts',
];
const _sounds = [
  'opus.ogg',
  'noindex.mp3',
  'tone.flac',
  'tone.wav',
  'tone.aac',
  'tone.mka',
];

/// In these nobody can seek: Media3 goes by an index that they don't have. It could guess the places in a bare AAC file,
/// but reads 20 s of it first, and that is how long a radio station would be silent.
const _withoutPlaces = {'noindex.flv', 'tone.aac'};

/// Its samples go to the sound output as they are, and no decoder is asked.
const _plain = 'tone.wav';

void main() {
  useDevice();

  for (final file in [..._films, ..._sounds]) {
    testWidgets('$file plays, seeks to its middle, and ends', (tester) async {
      final player = await Harness.start(tester);
      await _open(player, file);
      await _playTo(player, _second * 3);
      final decoders = [
        for (final it in player.said.whereType<DecoderSelected>())
          '${it.type.name}: ${it.name}',
      ];
      final now = player.engine.current;
      debugPrint(
        'CONTAINER $file | ${now.duration} | seeks: ${now.isSeekable} | '
        '${now.videoWidth} x ${now.videoHeight} | ${decoders.join(', ')}',
      );
      expect(
        {for (final it in player.said.whereType<DecoderSelected>()) it.type},
        {
          if (_films.contains(file)) TrackType.video,
          if (file != _plain) TrackType.audio,
        },
      );
      if (_films.contains(file)) expect(now.videoWidth, 640);

      if (_withoutPlaces.contains(file)) {
        expect(now.isSeekable, isFalse, reason: 'it can by now: say so here');
      } else {
        expect(now.isSeekable, isTrue);
        final length = file == 'disc.m2ts' ? _second * 12 : _second * 20;
        expect(
          (now.duration - length).abs(),
          lessThan(const Duration(milliseconds: 400)),
        );
        await player.engine.seekTo(length ~/ 2);
        await _playTo(player, length ~/ 2 + _second * 2);
        expect(player.engine.current.clock.now, lessThan(length));
        // The rest is more of the same, up to the end.
        await player.engine.seekTo(length - _second * 2);
      }
      await player.event<Ended>(limit: const Duration(seconds: 40));
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  testWidgets('each sound of a disc plays', (tester) async {
    final player = await Harness.start(tester);
    await _open(player, 'disc.m2ts');
    final told = await player.event<TracksChanged>(
      where: (it) => it.tracks.isNotEmpty,
    );
    final sounds = [
      for (final it in told.tracks)
        if (it.ref.type == TrackType.audio) it,
    ];
    expect(sounds, hasLength(3));
    for (final track in sounds) {
      await player.engine.selectTrack(track.ref);
      await player.engine.seekTo(_second * 4);
      await _playTo(player, _second * 6);
      debugPrint(
        'CONTAINER disc.m2ts | sound: ${track.codec}, '
        '${track.channels} channels',
      );
    }
    final decoders = {
      for (final it in player.said.whereType<DecoderSelected>())
        if (it.type == TrackType.audio) it.name,
    };
    debugPrint('CONTAINER disc.m2ts | sounds decoded by $decoders');
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}

Future<void> _open(Harness player, String file) => player.open(
  RemoteSource(
    uri: mediaUri('containers', 'accept/containers/$file'),
    mediaType: MediaType.progressive,
  ),
  budget: _tenSeconds,
);

/// Plays until [place], and says at once when the film fails.
Future<void> _playTo(Harness player, Duration place) async {
  await player.until(
    '$place in',
    (it) =>
        player.said.whereType<Failed>().isNotEmpty ||
        it.clock.playing && it.clock.now >= place,
  );
  expect(player.said.whereType<Failed>(), isEmpty);
}
