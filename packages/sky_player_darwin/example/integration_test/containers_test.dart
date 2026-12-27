// What people have beside MP4 and Matroska: one short film of each container,
// and sound alone. Who reads the file matters here, not which decoder plays it.
//
// Make the media first (`tool/qoe/README.md` says what each file is), then serve
// them from the repository's root:
//   bash tool/qoe/mkaccept.sh tool/qoe/media containers
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/containers_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
//
// Each prints one line "CONTAINER …" with what played it.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

const _films = [
  'film.mov',
  'film.3gp',
  'film.flv',
  'noindex.flv',
  'vp9_opus.webm',
  'vp8_vorbis.webm',
  // A transport stream under a wrong name.
  'stream.mp4',
  // Blu-ray's own transport stream.
  'ac3.m2ts',
  'dts.m2ts',
  _disc,
];

/// AVPlayer shows neither VP8 nor VP9. On iPhone and iPad AetherEngine draws
/// them itself; on a Mac the film moves to mpv, which is one failure, reported
/// and recovered from.
const _notForAVPlayer = ['vp9_opus.webm', 'vp8_vorbis.webm'];

/// Its sounds are what only discs have: TrueHD, plain samples and E-AC-3.
const _disc = 'disc.m2ts';

const _sounds = [
  'opus.ogg',
  'noindex.mp3',
  'tone.flac',
  'tone.wav',
  'tone.aac',
  'tone.mka',
];

void main() {
  startDeviceTests();

  for (final file in [..._films, ..._sounds]) {
    testWidgets('$file plays, seeks to its middle, and ends', (tester) async {
      final rig = await _open(tester, file);
      await rig.playsOn(seconds: 2);
      final stats = await rig.engine.stats();
      debugPrint(
        'CONTAINER $file: ${rig.now.route}, ${rig.now.duration}, '
        'seeks: ${rig.now.isSeekable}, ${stats.videoDecoder}, '
        '${rig.now.videoWidth} x ${rig.now.videoHeight}',
      );
      if (_films.contains(file)) expect(rig.now.videoWidth, 640);
      final moves = Platform.isMacOS && _notForAVPlayer.contains(file);
      if (moves) expect(rig.now.route, 'mpv');
      if (Platform.isMacOS) expect(rig.now.route, isNot('aether.software'));

      final length = file == _disc ? _second * 12 : _second * 20;
      expect(rig.now.isSeekable, isTrue);
      expect(rig.now.duration, closeToTime(length, _second ~/ 2));
      await rig.engine.seekTo(length ~/ 2);
      await rig.playsOn();
      expect(rig.place, closeToTime(length ~/ 2 + _second * 1.5, _second * 2));
      // The rest is more of the same, up to the end.
      await rig.engine.seekTo(length - _second * 2);
      await rig.until('it ends', () => rig.now.state == PlaybackState.ended);
      expect(rig.failures.map((it) => (it.kind, it.recoverable)), [
        if (moves) (FailureKind.decoder, true),
      ]);
    });
  }

  testWidgets('each sound of a disc plays', (tester) async {
    final rig = await _open(tester, _disc);
    await rig.playsOn();
    // Beside TrueHD a disc packs the same sound as AC-3, which FFmpeg lists as a
    // stream of its own. In this one it is empty.
    final sounds = [
      for (final it in rig.engine.tracks)
        if (it.ref.type == TrackType.audio && (it.channels ?? 0) > 0) it,
    ];
    expect(sounds, hasLength(3));
    for (final track in sounds) {
      await rig.engine.selectTrack(track.ref);
      await rig.engine.seekTo(_second * 4);
      await rig.playsOn(seconds: 2);
      debugPrint(
        'CONTAINER $_disc, a sound: ${track.codec}, '
        '${track.channels} channels, ${rig.now.route}',
      );
    }
    expect(rig.failures, isEmpty);
  });
}

Future<Rig> _open(WidgetTester tester, String file) async {
  final origin = await Origin.start('containers');
  final rig = Rig();
  await rig.show(tester);
  await rig.open(origin.film('accept/containers/$file'));
  return rig;
}
