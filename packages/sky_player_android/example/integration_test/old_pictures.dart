import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// Who may decode a film besides our own library, which names itself
/// `ffmpeg9.1-…`. NextLib's FFmpeg (`ffmpegLavc…`) never may.
///
/// Nobody else is right for MPEG-4 in an AVI, DivX 3, VC-1 and a Video CD: the
/// devices have no decoder for them, or one that isn't asked, because on some
/// it paints rubbish. MPEG-2 is the device's by itself where it has a decoder,
/// as the TVs have (`c2.android.mpeg2.decoder`), and the phones have none.
/// Media3 takes MPEG-1 in a transport stream for MPEG-2. With "software first"
/// all of it is ours.
const _deviceMay = {
  'mpeg2_576i.ts',
  'mpeg2_1080i.ts',
  'mpeg2_576p.ts',
  'mpeg1.ts',
};

/// In these nobody can seek. The two in MPEG-2 end in 1080i with so many bits
/// that Media3 finds no clock in the last 600 packets, and so no length. The
/// other one has no index.
const _withoutPlaces = {'mpeg2_1080i.ts', 'sizes.ts', 'xvid_broken.avi'};

/// So many pictures have to be shown in a stretch of a second or more. One
/// alone may be the picture that stands still while the sound goes on, and more
/// would ask how fast this Mac is.
const _moves = 2;

/// Old formats: who decodes them, and what that looks like. No part of
/// the suite: its films are a set of their own, `mkaccept.sh MEDIA_DIR old`, and
/// how it looks is in the pictures that it takes. testsrc2 has the time and the
/// picture's number in its corner. The `OLD` lines of the log have the rest.
///
/// A test here is red where somebody else decodes than should ([_deviceMay]),
/// where the picture stands still, before the jump or behind it, where there is
/// no jump, and where the film doesn't come to its end. Of a spoiled film the
/// engine may make what it can, but it has to end or fail.
void main() {
  // The lines of the log before that are another run's.
  final began = DateTime.now();
  useDevice();

  testWidgets('what the device has', (tester) async {
    final all = await shell(
      'dumpsys media.player | grep -iE -A12 '
      "'Media type .video/(mp4v|mpeg|mp42|mp43|divx|wvc1|vc1)'",
    );
    for (final line in all.split('\n')) {
      debugPrint('OLD device $line');
    }
  });

  for (final (file, ways) in _films) {
    for (final way in ways) {
      testWidgets('$file, ${way.name}', (tester) async {
        final player = await Harness.start(tester);
        // With its ending: mpeg1.ts and mpeg1.mpg are two films.
        final name = '${_plain(file)}_${way.name}';
        await _open(player, file, way);
        await _playTo(player, _second * 2);
        // Through more than one group of pictures, and some with B-frames.
        await _playOn(player, _second * 3, name);
        await _shoot(player, '${name}_played');
        final mayBeDevices = way == _auto && _deviceMay.contains(file);
        _expectDecoder(player, mayBeDevices: mayBeDevices);
        if (_withoutPlaces.contains(file)) {
          debugPrint('OLD $name can seek: ${player.engine.current.isSeekable}');
        } else {
          expect(player.engine.current.isSeekable, isTrue, reason: 'no jump');
          await player.engine.seekTo(const Duration(milliseconds: 12400));
          await player.engine.play();
          // The first picture there is shown even if no other follows.
          await _playTo(player, const Duration(milliseconds: 12600));
          await _playOn(player, _second, '$name after the seek');
          await _shoot(player, '${name}_sought');
        }
        await player.engine.play();
        await _playToEnd(player);
        expect(_failure(player), isNull, reason: 'it breaks off');
        _expectDecoder(player, mayBeDevices: mayBeDevices);
        debugPrint(
          'OLD $name ends at ${player.engine.current.clock.now} '
          'of ${player.engine.current.duration}',
        );
        expect(player.said, contains(const Ended()));
      });
    }
  }

  // Android puts another window behind the same surface then.
  testWidgets('left and come back to, playing and paused', (tester) async {
    final player = await Harness.start(tester);
    await _open(player, 'xvid_b.avi', _auto);
    await _playTo(player, _second * 2);
    await leaveApp('home', _second * 3);
    await _playTo(player, player.engine.current.clock.now + _second * 2);
    await _shoot(player, 'xvid_b_avi_auto_left');
    await leaveApp('home', _second * 3);
    await Future<void>.delayed(_second * 2);
    await takeShot('xvid_b_avi_auto_back');
    expect(player.engine.current.paused, isTrue);
    expect(_failure(player), isNull);
  });

  // Android 9 to 13 refuses that where it is asked in the NDK's way. As RGBA the
  // same picture costs a weak TV far more, and nobody sees a difference. Newer
  // ones may not say how long a row is, and then there is no other way.
  testWidgets('pictures of ours go out as YV12', (tester) async {
    final forms = {
      for (final it in RegExp(
        r'SkyPlayer.* in form (-?\d+.*)',
      ).allMatches(await ownLog(since: began)))
        it[1]!.trim(),
    };
    debugPrint('OLD forms $forms');
    final sdk = int.parse(await shell('getprop ro.build.version.sdk'));
    expect(
      forms,
      anyOf([
        {'${0x32315659}'},
        if (sdk > 33) {'1 (the surface names no row length)'},
      ]),
    );
  });

  // Whether they sound right only an ear can tell. Of blocks that are cut in the
  // wrong places MS ADPCM calls nearly all broken, WMA a third, and IMA none.
  testWidgets('sounds of ours come in whole blocks', (tester) async {
    final all = RegExp(
      r'(ffmpeg9.1-(?:adpcm|wma)\S+) had (\d+) blocks, (\d+) of them broken',
    ).allMatches(await ownLog(since: began)).toList();
    for (final it in all) {
      debugPrint('OLD ${it[0]}');
    }
    expect({for (final it in all) it[1]}, hasLength(4));
    for (final it in all) {
      expect(int.parse(it[2]!), greaterThan(0), reason: it[0]);
      expect(it[3], '0', reason: it[0]);
    }
  });

  for (final file in _spoiled) {
    testWidgets('spoiled, $file', (tester) async {
      final player = await Harness.start(tester);
      final name = 'spoiled_${_plain(file)}';
      await _open(player, 'spoiled/$file', _auto);
      await _playToEnd(player);
      _say(player, name);
      final stats = await player.engine.stats();
      debugPrint(
        'OLD $name ends at ${player.engine.current.clock.now}, '
        '${stats.renderedFrames} shown, ${stats.droppedFrames} dropped',
      );
    });
  }
}

/// A name for the log and the pictures, and how the engine is set.
typedef _Way = ({String name, EngineOptions options});

const _Way _auto = (name: 'auto', options: EngineOptions());
// A TV has no FFmpeg for pictures by itself. With "software first" it has.
const _Way _sw = (
  name: 'sw',
  options: EngineOptions(decoderMode: DecoderMode.swPlusHw),
);
// Woven pictures as they are: how they look, and what making them whole costs.
const _Way _woven = (
  name: 'woven',
  options: EngineOptions(
    decoderMode: DecoderMode.swPlusHw,
    deinterlace: DeinterlaceMode.off,
  ),
);
const _films = [
  ('mpeg2_576i.ts', [_auto, _sw, _woven]),
  ('mpeg2_1080i.ts', [_auto, _sw, _woven]),
  ('mpeg2_576p.ts', [_auto, _sw]),
  ('mpeg1.ts', [_auto, _sw]),
  ('mpeg1.mpg', [_auto]),
  ('xvid.avi', [_auto]),
  ('xvid_b.avi', [_auto]),
  ('xvid_packed.avi', [_auto]),
  // Their sound is cut anywhere, and none of its decoders finds the frames.
  ('xvid_cut.avi', [_auto]),
  ('xvid_cut_ac3.avi', [_auto]),
  ('xvid_cut_mp2.avi', [_auto]),
  ('xvid_cut_dts.avi', [_auto]),
  // Its header says 0 where Media3 divides by it.
  ('xvid_untold.avi', [_auto]),
  // Its recorder died: no size, no index, and half a piece at its end.
  ('xvid_broken.avi', [_auto]),
  // In three parts, as each AVI of more than a gigabyte. It plays over the
  // border after 4 s, jumps behind that after 10 s, and ends where the last does.
  ('xvid_parts.avi', [_auto]),
  // Their sound is ours to decode, too.
  ('xvid_adpcm_ms.avi', [_auto]),
  ('xvid_adpcm_ima_wav.avi', [_auto]),
  ('xvid_wmav1.avi', [_auto]),
  ('xvid_wmav2.avi', [_auto]),
  ('divx3_div3.avi', [_auto]),
  ('divx3_mp43.avi', [_auto]),
  ('divx3_mp42.avi', [_auto]),
  ('vc1_SA20021.mkv', [_auto]),
  ('vc1_SA10143.mkv', [_auto]),
  ('sizes.ts', [_sw]),
  ('sizes.avi', [_auto]),
];
const _spoiled = [
  'mpeg2_576i.ts',
  'mpeg1.ts',
  'mpeg1.mpg',
  'xvid_b.avi',
  'xvid_packed.avi',
  'divx3_div3.avi',
  'divx3_mp43.avi',
  'divx3_mp42.avi',
  'vc1_SA20021.mkv',
  'vc1_SA10143.mkv',
];

String _plain(String file) => file.replaceAll('.', '_').toLowerCase();

bool _forPicture(DecoderSelected it) => it.type == TrackType.video;

Failed? _failure(Harness player) =>
    player.said.whereType<Failed>().where((it) => !it.recoverable).lastOrNull;

Future<void> _open(Harness player, String file, _Way way) async {
  await player.engine.configure(way.options);
  await player.open(
    RemoteSource(
      uri: mediaUri('old-${way.name}', 'accept-old/$file'),
      mediaType: MediaType.progressive,
    ),
  );
}

/// The one that decodes the picture now: whoever stepped in for it, too.
void _expectDecoder(Harness player, {required bool mayBeDevices}) {
  final all = player.said.whereType<DecoderSelected>().where(_forPicture);
  expect(all, isNotEmpty, reason: 'no picture, and it says nothing');
  final name = all.last.name;
  final isOurs = name.startsWith('ffmpeg9.1-');
  // Android's own names, on Android 9 and since.
  final isDevices = name.startsWith('OMX.') || name.startsWith('c2.');
  expect(isOurs || mayBeDevices && isDevices, isTrue, reason: '$name decodes');
}

/// Plays for so much of the film as [time], and more than one picture has to be
/// shown in it. It counts from where the film is, however late that is noticed.
Future<void> _playOn(Harness player, Duration time, String name) async {
  final before = await player.engine.stats();
  await _playTo(player, player.engine.current.clock.now + time);
  _say(player, name);
  expect(_failure(player), isNull, reason: 'it fails');
  final now = await player.engine.stats();
  final shown = (now.renderedFrames ?? 0) - (before.renderedFrames ?? 0);
  final dropped = now.droppedFrames - before.droppedFrames;
  debugPrint('OLD $name in $time: $shown shown, $dropped dropped');
  expect(shown, greaterThanOrEqualTo(_moves), reason: 'the picture stands');
}

/// Plays until [place], or until the film fails.
Future<void> _playTo(Harness player, Duration place) => waitUntil(
  () =>
      _failure(player) != null ||
      player.engine.current.clock.playing &&
          player.engine.current.clock.now >= place,
  orSay: () => 'it neither plays nor fails: ${player.engine.current}',
  limit: const Duration(seconds: 90),
);

/// Plays until the film is over, or fails.
Future<void> _playToEnd(Harness player) => waitUntil(
  () => _failure(player) != null || player.said.contains(const Ended()),
  orSay: () => 'it neither ends nor fails: ${player.engine.current}',
  limit: const Duration(seconds: 90),
);

Future<void> _shoot(Harness player, String name) async {
  await player.engine.pause();
  await player.until('paused', (it) => it.paused && !it.clock.playing);
  debugPrint('OLD shot $name at ${player.engine.current.clock.now}');
  await takeShot(name);
}

void _say(Harness player, String name) {
  final now = player.engine.current;
  final decoders = [
    for (final it in player.said.whereType<DecoderSelected>())
      '${it.type.name}: ${it.name} (${it.hardware ? 'hardware' : 'software'})',
  ];
  final retried = player.said.whereType<Failed>().where((it) => it.recoverable);
  debugPrint(
    'OLD $name | ${_failure(player)?.message ?? 'plays'} | '
    '${decoders.join(', ')} | ${now.videoWidth} x ${now.videoHeight}'
    '${retried.isEmpty ? '' : ' | tried again after: ${retried.map((it) => it.message).join('; ')}'}',
  );
}
