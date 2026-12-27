import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';
import 'support/subtitle_files.dart';

const _second = Duration(seconds: 1);
const _fifteenSeconds = BufferBudget(
  maxBytes: 64 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 15),
  startBuffer: _second,
  afterRebuffer: _second,
  backBuffer: Duration.zero,
  diskCacheBytes: 0,
);

/// Subtitles in the film and beside it: that they show, that they do when they
/// are due, and that the film doesn't notice.
void main() {
  useDevice();

  testWidgets('A13 subtitles and audio switch with FFmpeg decoders on', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.engine.configure(
      const EngineOptions(decoderMode: DecoderMode.swPlusHw),
    );
    await player.open(_film('a13'));
    await player.until('playing', (it) => it.clock.playing);

    expect(await player.engine.addSubtitle(_file('a13', 'subs_eng.srt')), true);
    // It is on the list by the time that the answer is there.
    expect(_selected(player, TrackType.text)?.ref.id, 'x:0');
    await _shows(player, 'ENG');

    await _pick(player, TrackType.audio, 'ja');
    await _shows(player, 'ENG');
    await _pick(player, TrackType.text, 'es');
    await _shows(player, 'SPA');
    await player.engine.selectTrack(const TrackRef.off(TrackType.text));
    await waitUntil(
      () async => (await subtitles()).isEmpty,
      orSay: () => 'the text is still there',
    );
    final sound = player.said.whereType<DecoderSelected>().last;
    expect(sound.name, startsWith('ffmpeg'));
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('a dead subtitle link does not stop the video', (tester) async {
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(_film('dead'));
    await player.until('playing', (it) => it.clock.playing);
    final from = player.said.length;
    final at = player.engine.current.clock.now;
    final waited = Stopwatch()..start();
    for (final uri in [
      mediaUri('dead', 'nothing_here.srt'),
      Uri.parse('http://10.0.2.2:1/refused.srt'),
      Uri.parse('http://no-such-host.invalid/film.srt'),
      // A film is no subtitle, however large it is.
      mediaUri('dead', 'prog.mp4'),
    ]) {
      expect(
        await player.engine.addSubtitle(ExternalSubtitle(uri: uri)),
        false,
      );
    }
    waited.stop();
    debugPrint('DEAD links took ${waited.elapsedMilliseconds} ms');
    final snapshots = player.said.skip(from).whereType<PlayerSnapshot>();
    expect(snapshots.map((it) => it.state), everyElement(PlaybackState.ready));
    expect(
      player.engine.current.clock.now - at,
      greaterThan(waited.elapsed * 0.8),
    );
    expect(player.said.skip(from).whereType<PlayerEvent>(), isEmpty);

    // One that is still on its way when the film stops is answered then.
    final late = player.engine.addSubtitle(_file('dead', 'subs_eng.srt'));
    await player.engine.stop();
    expect(await late, anyOf(true, false));
    expect(await subtitles(), isEmpty);
    expect(
      (await requestsSince(since)).where((it) => it.path == '/prog.mp4').length,
      1,
    );
  });

  testWidgets('adding a subtitle makes no new media request', (tester) async {
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(_film('quiet'));
    await player.until('3 s in', (it) => it.clock.now > _second * 3);
    Future<int> asked() async =>
        (await requestsSince(since))
            .where((it) => it.path == '/prog.mkv')
            .length;
    final before = await asked();
    final from = player.said.length;
    for (final name in ['subs_eng.srt', 'subs_spa.srt']) {
      expect(await player.engine.addSubtitle(_file('quiet', name)), true);
      await _shows(player, name.substring(5, 8).toUpperCase());
    }
    expect(await asked(), before);
    final said = player.said.skip(from);
    expect(
      said.whereType<PlayerSnapshot>().map((it) => (it.state, it.paused)),
      everyElement((PlaybackState.ready, false)),
    );
    expect(said.whereType<DecoderSelected>(), isEmpty);
  });

  for (final (what, isFile) in [
    ("the film's own text", false),
    ('a file', true),
  ]) {
    testWidgets('$what shows when it is due, with any delay', (tester) async {
      // The film's own text can't come earlier than it is loaded.
      final player = await Harness.start(tester);
      await player.open(_film('delay$isFile'), budget: _fifteenSeconds);
      await player.until('playing', (it) => it.clock.playing);
      if (isFile) {
        await player.engine.addSubtitle(_file('delay', 'subs_eng.srt'));
      } else {
        await _pick(player, TrackType.text, 'en');
      }
      await _isOnTime(player, 0);
      await player.engine.seekTo(_second * 60);
      await _isOnTime(player, 0);
      // Later: also lines that have gone by, at once. Then earlier.
      for (final delay in [1500, 9000, -2500, 0]) {
        await player.engine.setDelays(subtitles: Duration(milliseconds: delay));
        await _isOnTime(player, delay);
      }
      await player.engine.setDelays(subtitles: const Duration(seconds: 2));
      await player.engine.seekTo(_second * 40);
      await _isOnTime(player, 2000, unsureFor: _second * 3);
      await player.engine.setRate(2);
      await _isOnTime(player, 2000);
      // It outlives the open.
      await player.open(
        _film('again$isFile'),
        start: _second * 30,
        budget: _fifteenSeconds,
      );
      await player.until('playing', (it) => it.clock.playing);
      if (isFile) {
        await player.engine.addSubtitle(_file('again', 'subs_eng.srt'));
      } else {
        await _pick(player, TrackType.text, 'en');
      }
      await _isOnTime(player, 2000, unsureFor: _second * 3);
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  // Channel 1 has a line of 3 s every 4 s from 12 s on, channel 3 one of 1.5 s
  // from 26 s on.
  for (final playlist in ['index', 'mp4', 'master', 'mp4_master']) {
    testWidgets('captions in the picture are offered once they are seen, and '
        'show: $playlist', (tester) async {
      final player = await Harness.start(tester);
      await player.open(_captions('seen', playlist));
      List<TrackInfo> offered() => [
        if (player.said.whereType<TracksChanged>().isNotEmpty)
          for (final it in _tracks(player))
            if (it.ref.type == TrackType.text) it,
      ];
      await waitUntil(
        () => offered().length == 2,
        orSay: () => '${offered().length} channels',
      );
      debugPrint('CAPTIONS ${offered().map((it) => it.ref.id)} of $playlist');
      expect(offered().map((it) => it.codec), everyElement('eia_608'));
      expect(offered().map((it) => it.language), everyElement(isNull));
      expect(_selected(player, TrackType.text), isNull);
      final [one, three] = offered();

      Future<void> says(String words) => waitUntil(
        () async => (await subtitles()).join() == words,
        orSay: () => 'no "$words" at ${player.engine.current.clock.now}',
      );
      await player.engine.selectTrack(one.ref);
      await player.engine.seekTo(_second * 15);
      await says('CC1 at 00:16');
      expect(
        player.engine.current.clock.now.inMilliseconds,
        inInclusiveRange(15800, 17500),
      );
      await says('');
      await player.engine.selectTrack(three.ref);
      await player.engine.seekTo(_second * 25);
      await says('CC3 at 00:26');
      // Both are still there, and under the same names.
      expect(offered().map((it) => it.ref), [one.ref, three.ref]);
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  for (final (why, playlist, seconds) in [
    ('the playlist says that there are none', 'none', 14),
    ('there is only room for them', 'empty', 8),
  ]) {
    testWidgets('no captions are offered where $why', (tester) async {
      final player = await Harness.start(tester);
      await player.open(_captions('none', playlist));
      await player.until('$seconds s in', (it) {
        return it.clock.now > _second * seconds;
      });
      expect(
        _tracks(player).where((it) => it.ref.type == TrackType.text),
        isEmpty,
      );
    });
  }

  testWidgets('a playlist that names its captions offers those and no others', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(_captions('named', 'named'));
    Iterable<(String?, String?)> offered() =>
        _tracks(player)
            .where((it) => it.ref.type == TrackType.text)
            .map((it) => (it.label, it.language));
    await player.until('2 s in', (it) => it.clock.now > _second * 2);
    expect(offered(), [('English', 'en')]);
    await player.engine.seekTo(_second * 25);
    await player.until('28 s in', (it) => it.clock.now > _second * 28);
    expect(offered(), [('English', 'en')], reason: 'channel 3 has spoken');
  });

  // Android's regular expressions are ICU's, and the tests of the reader run on
  // the JVM's.
  testWidgets('a file means the same as on the JVM', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_film('words'), start: _second, autoPlay: false);
    await player.until('ready', (it) => it.state == PlaybackState.ready);
    Future<List<String>> read(ExternalSubtitle file) async {
      expect(
        await player.engine.addSubtitle(file),
        true,
        reason: '${file.uri}',
      );
      // What draws a shape is a cue without words.
      return [...(await subtitles()).where((it) => it.trim().isNotEmpty)];
    }

    expect(
      await read(
        await srtOnDevice('words', [
          (
            0,
            60000,
            '<i>It\'s</i> <font color="#ff0000">Tom &amp; Jerry</font>\n- Yes',
          ),
        ]),
      ),
      ["It's Tom & Jerry\n- Yes"],
    );
    expect(
      await read(
        await srtOnDevice('many', [
          (0, 60000, r'{\an8}{\i1}A sign{\i0}'),
          (500, 60000, 'Grüße, Žižek, Ünal'),
          (600, 60000, 'Привет, мир — 你好 مرحبا'),
        ]),
      ),
      ['A sign', 'Grüße, Žižek, Ünal', 'Привет, мир — 你好 مرحبا'],
    );
    // For ICU this is a digit too, and `toInt` ended the app. It is no place,
    // so the tag may stay.
    expect(
      await read(
        await srtOnDevice('digit', [(0, 60000, '{\\an\u{1D7D6}}Sign')]),
      ),
      [endsWith('Sign')],
    );
    expect(
      await read(
        await onDevice(
          'words.vtt',
          'WEBVTT\n\n00:00.000 --> 01:00.000 line:10%\n'
              '<v Anna>A <c.yellow>yellow</c> <b>word</b></v>\n',
        ),
      ),
      ['A yellow word'],
    );
    expect(
      await read(
        await onDevice(
          'words.ass',
          '[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, '
              'MarginV, Effect, Text\n'
              r'Dialogue: 0,0:00:00.00,0:01:00.00,Default,,0,0,0,,'
              r'{\pos(960,200)\c&H0000FF&}One, two\Nthree'
              '\n'
              r'Dialogue: 0,0:00:00.00,0:01:00.00,Default,,0,0,0,,'
              r'{\p1}m 0 0 l 100 0 100 100{\p0}'
              '\n',
        ),
      ),
      ['One, two\nthree'],
    );
    expect(
      await read(
        await onDevice(
          'words.ttml',
          '<?xml version="1.0" encoding="utf-8"?><tt xmlns="http://www.w3.org/ns/ttml">'
              '<body><div><p begin="0s" end="60s">Line<br/>break</p></div></body></tt>',
        ),
      ),
      ['Line\nbreak'],
    );
    expect(
      (await read(_file('words', 'accept/subs_cp1251.srt'))).single,
      matches(RegExp('^[А-Яа-я]')),
    );
  });

  // Processor time, so a busy Mac doesn't count. It finds the changes by the names
  // of the engine's classes, which a release app doesn't have.
  testWidgets('what a change of the text costs the main thread', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(_film('cost'));
    await player.until('playing', (it) => it.clock.playing);
    const line =
        'A line of a film has about forty letters,\nand many have a second';
    for (final (name, cues) in [
      (
        'one',
        [for (var i = 0; i < 5000; i++) (i * 400, i * 400 + 380, '$line $i')],
      ),
      (
        'two at once',
        [
          for (var i = 0; i < 2500; i++) ...[
            (i * 400, i * 400 + 380, '$line $i'),
            (i * 400, i * 400 + 390, '{\\an8}$line above $i'),
          ],
        ],
      ),
    ]) {
      final asked = Stopwatch()..start();
      await player.engine.addSubtitle(
        await srtOnDevice('cost-${name.length}', cues),
      );
      debugPrint(
        'COST $name: 5,000 cues show after ${asked.elapsedMilliseconds} ms',
      );
      await subtitleCosts();
      final from = player.engine.current.clock.now;
      await player.until('15 s on', (it) => it.clock.now > from + _second * 15);
      final (:changes, :frames) = await subtitleCosts();
      debugPrint('COST $name: a change ${_sorted(changes)}');
      debugPrint('COST $name: the frame after it ${_sorted(frames)}');
      expect(changes.length, greaterThan(40));
    }
  }, skip: kReleaseMode);
}

String _sorted(List<Duration> times) {
  final all = times.map((it) => it.inMicroseconds).toList()..sort();
  if (all.isEmpty) return 'none';
  String at(double part) =>
      (all[(part * (all.length - 1)).round()] / 1000).toStringAsFixed(2);
  return '${all.length} times, median ${at(0.5)} ms, 9 of 10 under ${at(0.9)} ms, '
      'longest ${at(1)} ms';
}

RemoteSource _film(String tag) => RemoteSource(
  uri: mediaUri(tag, 'prog.mkv'),
  mediaType: MediaType.progressive,
);

RemoteSource _captions(String tag, String playlist) => RemoteSource(
  uri: mediaUri('$tag-$playlist', 'accept/captions/$playlist.m3u8'),
  mediaType: MediaType.hls,
);

ExternalSubtitle _file(String tag, String path) =>
    ExternalSubtitle(uri: mediaUri(tag, path));

List<TrackInfo> _tracks(Harness player) =>
    player.said.whereType<TracksChanged>().last.tracks;

TrackInfo? _selected(Harness player, TrackType type) =>
    _tracks(player)
        .where((it) => it.ref.type == type && it.selected)
        .firstOrNull;

Future<void> _pick(Harness player, TrackType type, String language) async {
  await waitUntil(
    () => player.said.whereType<TracksChanged>().isNotEmpty,
    orSay: () => 'no tracks',
  );
  await player.engine.selectTrack(
    _tracks(player)
        .firstWhere((it) => it.ref.type == type && it.language == language)
        .ref,
  );
  await waitUntil(
    () => _selected(player, type)?.language == language,
    orSay: () => 'not ${type.name} $language',
  );
}

/// Waits for a line in [language]. Three seconds of every four have one.
Future<void> _shows(Harness player, String language) => waitUntil(
  () async => (await subtitles()).join().startsWith('$language cue'),
  orSay: () => 'no line in $language at ${player.engine.current.clock.now}',
);

/// Looks at what shows for two lines, or longer: the line of the film's time less
/// [delayMs], and nothing between two. Within a fifth of a second of a
/// change either may show. [unsureFor] is how long nothing may show at the beginning.
Future<void> _isOnTime(
  Harness player,
  int delayMs, {
  Duration unsureFor = Duration.zero,
}) async {
  await player.until('playing', (it) => it.clock.playing);
  // What was called has to arrive.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  final from = player.engine.current.clock.now;
  final wrong = <String>[];
  final right = <String>{};
  final around = (200 * player.engine.current.clock.rate).round();
  while (player.engine.current.clock.now < from + _second * 9) {
    final before = player.engine.current.clock.now;
    final shown = (await subtitles()).join('+');
    final after = player.engine.current.clock.now;
    String due(int ms) {
      final at = ms - delayMs;
      return at < 0 || at % 4000 >= 3000 ? '' : 'ENG cue ${at ~/ 4000 + 1} ';
    }

    final could = {
      for (final ms in [-around, 0, around])
        ...[before, after].map((it) => due(it.inMilliseconds + ms)),
    };
    final isRight = could.any(
      (it) => it.isEmpty ? shown.isEmpty : shown.startsWith(it),
    );
    if (isRight) {
      right.add(shown);
    } else if (shown.isNotEmpty || before > from + unsureFor) {
      wrong.add('at $before: "$shown", not $could');
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  expect(wrong, isEmpty, reason: 'with a delay of $delayMs ms');
  expect(right.where((it) => it.isNotEmpty).length, greaterThanOrEqualTo(2));
}
