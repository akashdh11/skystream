import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/test_server.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'signs.dart';
import 'trial.dart';

/// E03 to E06, E08 and E09 of the engine's plan (NP-04, Task 23): films, sounds and
/// subtitles of kinds that are rarer. `tool/qoe/README.md` says what the files
/// are.
final films = [
  for (final (name, path, isOn, isOff) in [
    ('PGS', 'pgs.mkv', [3.5, 8.5], [6.0, 11.5]),
    ('VobSub', 'samples/vobsub.mkv', [3.5], <double>[]),
    // Between two of its pictures, which follow each other closely.
    ('DVB', 'samples/dvb.ts', [20.1, 25.2], [10.0]),
  ])
    Check('E03 subtitles that are pictures, $name', (it) async {
      await it.open('accept/$path');
      await it.until('it plays', () => it.now.state == PlaybackState.ready);
      await it.player.selectTrack(it.track(TrackType.text, (_) => true).ref);
      final shares = <double, double>{};
      for (final second in [...isOn, ...isOff]..sort()) {
        await it.pausesAt(second);
        shares[second] = (await _subtitles(it))?.share ?? 0;
      }
      expect(isOn.map((second) => shares[second]), everyElement(isPositive));
      expect(isOff.map((second) => shares[second]), everyElement(0));
      return {'percent': 100 * shares.values.reduce(max)};
    }),
  Check(
    'E04 Dolby Vision 5 and HDR10 look the same in SDR',
    needsScreen: _drawnByWindow,
    (it) async {
      // One film, encoded twice: shapes in violet on black.
      Future<Shot> shot(String name) async {
        await it.open(
          'accept/samples/Test-Jellyfin-1080p-$name.mp4',
          start: 3,
          autoPlay: false,
        );
        await it.untilAt(3);
        return Shot.of(it, 'window');
      }

      final hdr10 = await shot('HEVC-HDR10-5M');
      final vision = await shot('DV-P5');
      // As it looks to a player that knows nothing of Dolby Vision.
      await it.mpv.command(['vf', 'set', 'format:dolbyvision=no']);
      await waitFor(500);
      final plain = await Shot.of(it, 'window');
      await it.mpv.command(['vf', 'set', '']);

      final violet = hdr10.around(0.45, 0.2);
      expect(min(violet.r, violet.b), greaterThan(violet.g));
      final apart = _apart(vision, hdr10);
      final without = _apart(plain, hdr10);
      expect(apart, lessThan(25));
      expect(without, greaterThan(2 * apart));
      return {'apart': apart, 'without': without};
    },
  ),
  Check('E04 HLG in SDR', needsScreen: _drawnByWindow, (it) async {
    await it.open('accept/hlg.mp4', start: 2, autoPlay: false);
    await it.untilAt(2);
    final right = await Shot.of(it, 'window');
    // As it looks to a player that takes it for a plain film.
    await it.mpv.command([
      'vf',
      'set',
      'format:gamma=bt.1886:primaries=bt.709',
    ]);
    await waitFor(500);
    final plain = await Shot.of(it, 'window');
    await it.mpv.command(['vf', 'set', '']);

    final bars = [for (var i = 0; i < 6; i++) right.around(_bar(i), 0.35)];
    final off = _hlg.map(
      (looks) =>
          [for (final (i, bar) in bars.indexed) _bright(bar)!.to(looks[i])]
              .reduce(max),
    );
    expect(off.reduce(min), lessThan(15), reason: '$bars');
    var without = 0;
    for (final (i, bar) in bars.indexed) {
      without += bar.to(plain.around(_bar(i), 0.35));
    }
    without ~/= 6;
    // Nothing at all when nobody converts the film.
    expect(without, greaterThan(10), reason: '$bars');
    return {
      'without': without,
      for (final (i, (:r, :g, :b)) in bars.indexed)
        'bar${i + 1}': [r, g, b].reduce(max),
    };
  }),
  Check('E05 a file that is cut off', (it) async {
    // It promises 60 seconds and has 36.
    await it.open('accept/cut.mp4', start: 20);
    await it.untilAt(20);
    await it.until('it ends', () => it.events.any(isAnEnd), atMost: 40);
    expect(it.failures.single.kind, FailureKind.source);
    expect(it.events.whereType<Ended>(), isEmpty);
    expect(it.position, closeTo(36, 1));
    return {'at': it.position};
  }),
  Check('E05 the sound and the subtitle that fit the viewer', (it) async {
    // Sounds: commentary, English, Japanese. Subtitles: English for foreign
    // words only, English, Spanish (the default).
    var told = 0.0;
    for (final (wishes, sound, subtitle) in [
      (const TrackPreferences(), 'a:2', 's:3'),
      (
        const TrackPreferences(
          audioLanguages: ['en'],
          subtitleLanguages: ['en'],
        ),
        'a:2',
        's:2',
      ),
      (const TrackPreferences(audioLanguages: ['ja']), 'a:3', 's:3'),
      (
        const TrackPreferences(subtitles: SubtitleSelection.forcedOnly),
        'a:2',
        's:1',
      ),
      (const TrackPreferences(subtitles: SubtitleSelection.off), 'a:2', null),
    ]) {
      await it.open('accept/flags.mkv', preferences: wishes);
      await it.untilAt(0);
      String? playing(TrackType type) => it.player.tracks
          .where((it) => it.ref.type == type && it.selected)
          .firstOrNull
          ?.ref
          .id;
      // The tracks are told by themselves, on a slow computer after `ready`.
      final time = Stopwatch()..start();
      while (time.elapsedMilliseconds < 1000 &&
          (playing(TrackType.audio) == null ||
              playing(TrackType.text) == null && subtitle != null)) {
        await waitFor(1);
      }
      told = max(told, time.elapsedMicroseconds / 1e6);
      final reason = '$wishes: ${it.player.tracks}\n$it';
      expect(playing(TrackType.audio), sound, reason: reason);
      expect(playing(TrackType.text), subtitle, reason: reason);
      expect('a:${await it.ask('current-tracks/audio/id')}', sound);
      await it.playsOn();
    }
    return {'told': told};
  }),
  Check('E05 sound without a picture', (it) async {
    await it.open('accept/sound.m4a', start: 45);
    final began = await it.untilAt(45);
    expect(it.player.window?.isVisible, isNot(isFalse));
    expect(await it.sounds(), 'aac');
    await it.until('it ends', () => it.events.any(isAnEnd));
    expect(it.events.where(isAnEnd), [const Ended()]);
    expect(it.position, closeTo(60, 0.5));
    return {'began': began};
  }),
  Check('E06 Russian letters of an old encoding', (it) async {
    await it.open('prog.mp4', start: 61);
    await it.untilAt(61);
    final isThere = await it.player.addSubtitle(
      ExternalSubtitle(
        uri: testServer.resolve('accept/subs_cp1251.srt'),
        language: 'ru',
      ),
    );
    expect(isThere, isTrue);
    await it.pausesAt(65);
    expect(
      await it.ask('sub-text'),
      'Это русская реплика 17, время 01:04, я тебя вижу',
    );
    final drawn = await _subtitles(it);
    expect(drawn, isNotNull);
    return {'percent': 100 * drawn!.share};
  }),
  Check('E06 a red line at its place', (it) async {
    await it.open('accept/ass.mkv');
    await it.untilAt(0);
    await it.player.selectTrack(it.track(TrackType.text, (_) => true).ref);
    await it.pausesAt(4);
    final line = (await _subtitles(it))!;
    expect(line.x, closeTo(960 / 1920, 0.02));
    // The middle of its lower edge is at 200 of 1080.
    expect(line.y, inInclusiveRange(150 / 1080, 200 / 1080));
    final red = line.colours.where(
      (it) => it.r > 180 && it.g < 80 && it.b < 80,
    );
    expect(red.length / line.colours.length, greaterThan(0.2));
    return {'x': line.x, 'y': line.y};
  }),
  Check('E06 eight kinds of sound', (it) async {
    await it.open('accept/sounds.mkv');
    await it.untilAt(0);
    final codecs = <String>[];
    for (final sound in [
      for (final track in it.player.tracks)
        if (track.ref.type == TrackType.audio) track.ref,
    ]) {
      await it.player.selectTrack(sound);
      await it.until(
        'it plays $sound',
        () => it.track(TrackType.audio, (it) => it.selected).ref == sound,
      );
      codecs.add(await it.sounds());
    }
    expect(codecs, [
      ...['aac', 'ac3', 'eac3', 'dts', 'truehd', 'flac', 'opus', 'mp3'],
    ]);
    expect(it.failures, isEmpty);
    return const {};
  }),
  for (final (path, video, audio) in [
    ('hi10p.mkv', 'h264', 'flac'),
    ('tv_1080i.ts', 'h264', 'mp2'),
  ])
    Check('E06 $path plays', (it) async {
      await it.open('accept/$path');
      final picture = await it.untilAt(0);
      await it.playsOn(3);
      final landed = await it.lands(40);
      expect(await it.sounds(), audio);
      expect(await it.ask('current-tracks/video/codec'), video);
      expect(it.failures, isEmpty);
      return {'picture': picture, 'landed': landed};
    }),
  // The advertisement's sound has another format, so mpv closes its output and
  // opens a new one, twice. The position leaps there: each has its own clock.
  Check('E09 a film with an advertisement in it', (it) async {
    await it.open('accept/cuts/index.m3u8', start: 14);
    await it.untilAt(14);
    var played = 0.0;
    var at = it.position;
    final took = await it.until('it has played for 18 seconds', () {
      final step = it.position - at;
      at += step;
      if (step > 0 && step < 1) played += step;
      return played > 18;
    }, atMost: 45);
    expect(it.failures, isEmpty);
    return {'took': took};
  }),
  // The app is judged by the same for three minutes: `ass-heavy` in
  // `tool/qoe/report.py`.
  Check(
    'E08 many moving signs',
    minutes: 3,
    needsScreen: 'only a window draws the signs',
    (it) async {
      await it.open('accept/ass_heavy.mkv');
      await it.untilAt(0);
      await showSigns(it, on: true);
      await it.playsOn(10);
      final signs = await playAndCount(it, seconds: 40);
      final grown = grownBy(signs.memory);
      await showSigns(it, on: false);
      await it.playsOn(3);
      final without = (await playAndCount(it, seconds: 15)).shown;
      expect(it.stoodFor, lessThan(1));
      expect(it.failures, isEmpty);
      expect(signs.shown, greaterThan(0.9 * without));
      expect(grown, lessThan(50));
      return {
        'with': signs.shown,
        'without': without,
        'dropped': signs.dropped,
        'megabytes': grown,
      };
    },
  ),
];

const _drawnByWindow = 'only what draws the window changes the colours';

/// The six bars of the HLG film as a screen without HDR shows them, looked at on
/// 2026-12-22 in Windows and on 2026-12-23 in Ubuntu. The brighter a screen shows
/// them, the paler they get. Each counts as if it were as bright as it can be.
const _hlg = <List<Rgb>>[
  [
    (r: 255, g: 0, b: 0),
    (r: 0, g: 255, b: 0),
    (r: 255, g: 206, b: 0),
    (r: 0, g: 10, b: 255),
    (r: 255, g: 0, b: 241),
    (r: 0, g: 226, b: 255),
  ],
  [
    (r: 255, g: 33, b: 10),
    (r: 0, g: 255, b: 0),
    (r: 255, g: 223, b: 10),
    (r: 0, g: 60, b: 255),
    (r: 255, g: 49, b: 250),
    (r: 0, g: 232, b: 255),
  ],
];

/// Where the middle of a bar is.
double _bar(int index) => (index + 0.5) / 6;

/// What the subtitles change in the picture that shows, null if nothing.
Future<Difference?> _subtitles(Trial it) async =>
    (await Shot.of(it, 'subtitles')).from(await Shot.of(it, 'video'));

/// How far the colours of two pictures are apart: the mean over the places of
/// 144 where both have one.
///
/// Each colour counts as if it were as bright as it can be. Dolby Vision says
/// how bright each scene is, HDR10 only how bright the film may get, so one is
/// drawn brighter than the other.
double _apart(Shot one, Shot other) {
  final all = <int>[];
  for (var i = 0; i < 144; i++) {
    final (x, y) = ((i % 16 + 0.5) / 16, (i ~/ 16 + 0.5) / 9);
    if ((_bright(one.around(x, y)), _bright(other.around(x, y))) case (
      final here?,
      final there?,
    )) {
      all.add(here.to(there));
    }
  }
  expect(all, hasLength(greaterThan(40)));
  return all.reduce((a, b) => a + b) / all.length;
}

Rgb? _bright(Rgb it) {
  final most = [it.r, it.g, it.b].reduce(max);
  if (most < 40) return null;
  int part(int of) => of * 255 ~/ most;
  return (r: part(it.r), g: part(it.g), b: part(it.b));
}
