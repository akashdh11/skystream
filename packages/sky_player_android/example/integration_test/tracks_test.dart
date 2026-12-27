import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// The tracks of real files, on real decoders: what is told, what is picked,
/// and that a change of one leaves the film where it was.
void main() {
  useDevice();

  for (final (name, path, type) in [
    ('prog.mkv', 'prog.mkv', MediaType.progressive),
    ('hls/master.m3u8', 'hls/master.m3u8', MediaType.hls),
  ]) {
    testWidgets('$name changes its sound and its subtitles, and plays on', (
      tester,
    ) async {
      final player = await Harness.start(tester);
      await player.open(
        RemoteSource(uri: mediaUri('switch', path), mediaType: type),
      );
      await player.until('5 s in', (it) => it.clock.now > _second * 5);
      final tracks = _tracks(player);
      debugPrint('TRACKS of $name: ${tracks.map(_line).join('; ')}');
      expect(
        [for (final it in tracks) (it.ref.type, it.language)],
        containsAll(<(TrackType, String?)>[
          (TrackType.audio, 'en'),
          (TrackType.audio, 'ja'),
          (TrackType.text, 'en'),
          (TrackType.text, 'es'),
        ]),
      );
      expect(_selected(player, TrackType.audio)?.language, 'en');

      for (final (type, language) in [
        (TrackType.audio, 'ja'),
        (TrackType.text, 'es'),
        (TrackType.text, 'en'),
        (TrackType.audio, 'en'),
      ]) {
        final at = player.engine.current.clock.now;
        final from = player.said.length;
        final asked = Stopwatch()..start();
        await player.engine.selectTrack(
          tracks
              .firstWhere(
                (it) => it.ref.type == type && it.language == language,
              )
              .ref,
        );
        await _untilSelected(player, type, language);
        await player.until('playing', (it) => it.clock.playing);
        debugPrint(
          'SWITCH of $name to ${type.name} $language: '
          'after ${asked.elapsedMilliseconds} ms',
        );
        final said = player.said.skip(from).whereType<PlayerSnapshot>();
        expect(
          said.map((it) => it.clock.anchor),
          everyElement(greaterThan(at - _second)),
        );
        expect(
          said.map((it) => it.state),
          isNot(contains(PlaybackState.opening)),
        );
      }
      await player.engine.selectTrack(const TrackRef.off(TrackType.text));
      await _untilSelected(player, TrackType.text, null);
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  testWidgets('a quality is pinned and set free again', (tester) async {
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(_ladder('pin'));
    await player.until('playing', (it) => it.clock.playing);
    final heights = {
      for (final it in _tracks(player))
        if (it.ref.type == TrackType.video) it.height: it.ref,
    };
    // A device may have no decoder for the tallest.
    expect(heights.keys, containsAll(<int>[480, 720]));

    // By what its decoder was given. The size of the picture is what the decoder
    // says, and the emulator's says nothing of a new one in the middle.
    Future<void> untilPlays(String what, bool Function(int lines) isIt) =>
        player.until(
          what,
          (it) =>
              it.clock.playing &&
              isIt(_selected(player, TrackType.video)?.height ?? 0),
        );
    Future<List<String>> loaded() async => [
      for (final it in await requestsSince(since))
        if (RegExp(r'/v\d+/seg').hasMatch(it.path)) it.path,
    ];

    for (final lines in [480, 720, 480]) {
      await player.engine.selectTrack(heights[lines]!);
      await untilPlays('$lines lines', (it) => it == lines);
      final before = (await loaded()).length;
      // Farther than what is loaded.
      final target = player.engine.current.clock.now + _second * 120;
      await player.engine.seekTo(target);
      await player.until('on', (it) => it.clock.now > target + _second * 5);
      expect(
        (await loaded()).skip(before),
        allOf(isNotEmpty, everyElement(contains('/v$lines/'))),
      );
      expect(_selected(player, TrackType.video)?.height, lines);
      debugPrint(
        'QUALITY $lines lines are picked, and the picture has '
        '${player.engine.current.videoHeight}',
      );
    }
    await player.engine.selectTrack(const TrackRef.auto(TrackType.video));
    // The origin is quick, so it doesn't stay with the lowest by itself.
    await untilPlays('better again', (it) => it > 480);
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('a limit holds for the automatic quality, and not for a pick', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(
      _ladder('limit'),
      preferences: const TrackPreferences(maxVideoHeight: 720),
    );
    await player.until('10 s in', (it) => it.clock.now > _second * 10);
    expect(
      player.said.whereType<VideoSizeChanged>().map((it) => it.height),
      everyElement(lessThanOrEqualTo(720)),
    );
    await player.open(
      _ladder('below'),
      preferences: const TrackPreferences(maxVideoHeight: 240),
    );
    await player.until('playing', (it) => it.clock.playing);
    expect(player.engine.current.videoHeight, 480);
  });

  testWidgets('flags.mkv starts with what is wished for', (tester) async {
    final player = await Harness.start(tester);
    // Its sounds: a commentary, the film in English (default) and in Japanese.
    // Its subtitles: English forced, English, Spanish (default).
    const wishes = [
      (TrackPreferences(), 'en', 'es'),
      (
        TrackPreferences(audioLanguages: ['ja'], subtitleLanguages: ['en']),
        'ja',
        'en',
      ),
      (TrackPreferences(subtitles: SubtitleSelection.off), 'en', null),
      (
        TrackPreferences(subtitles: SubtitleSelection.forcedOnly),
        'en',
        'en forced',
      ),
      (
        TrackPreferences(
          audioLanguages: ['ja'],
          subtitles: SubtitleSelection.forcedOnly,
        ),
        'ja',
        null,
      ),
      (TrackPreferences(subtitleLanguages: ['fr', 'es']), 'en', 'es'),
    ];
    for (final (index, (wish, sound, subtitle)) in wishes.indexed) {
      await player.open(
        RemoteSource(
          uri: mediaUri('wish$index', 'accept/flags.mkv'),
          mediaType: MediaType.progressive,
        ),
        preferences: wish,
      );
      await player.until('playing', (it) => it.clock.playing);
      final heard = _selected(player, TrackType.audio)!;
      final shown = _selected(player, TrackType.text);
      debugPrint(
        'WISH $index: ${_line(heard)}; ${shown == null ? 'no subtitles' : _line(shown)}',
      );
      expect(heard.language, sound, reason: 'wish $index');
      expect(heard.flags, isNot(contains(TrackFlag.commentary)));
      final isForced = shown?.flags.contains(TrackFlag.forced) ?? false;
      expect(
        shown == null ? null : '${shown.language}${isForced ? ' forced' : ''}',
        subtitle,
        reason: 'wish $index',
      );
    }
    // The first that was told is the first that played: nothing else began.
    final first = player.said.whereType<TracksChanged>().first.tracks;
    expect(
      first.where((it) => it.selected && it.ref.type == TrackType.audio),
      hasLength(1),
    );
  });

  // Android's regular expressions are ICU's and not the JVM's, on which the
  // rules for titles have their tests.
  testWidgets('titles mean the same as on the JVM', (tester) async {
    const commentary = {TrackFlag.commentary};
    const forced = {TrackFlag.forced};
    const hearing = {TrackFlag.hearingImpaired};
    const titles = <String, (String?, Set<TrackFlag>)>{
      "Director's Commentary": (null, commentary),
      'Комментарии режиссёра': (null, commentary),
      'オーディオコメンタリー': (null, commentary),
      '导演评论': (null, commentary),
      'Comment te dire adieu': (null, {}),
      'English (Forced)': ('en', forced),
      'Forçadas': (null, forced),
      'Форсированные': (null, forced),
      'English (non forced)': ('en', {}),
      'Reinforced': (null, {}),
      'English [SDH]': ('en', hearing),
      'Deutsch für Hörgeschädigte': ('de', hearing),
      'Для слабослышащих': (null, hearing),
      'Accents': (null, {}),
      'Português (Brasil)': ('pt-BR', {}),
      'Latino': ('es-419', {}),
      'Castellano 5.1': ('es-ES', {}),
      '简体中文': ('zh-Hans', {}),
      '[Tel] DD+ 5.1': ('te', {}),
      'Hin - AAC': ('hi', {}),
      'Fra Diavolo': (null, {}),
      'DTS': (null, {}),
    };
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(
        uri: mediaUri('titles', 'accept/sound.m4a'),
        mediaType: MediaType.progressive,
        subtitles: [
          for (final title in titles.keys)
            ExternalSubtitle(
              uri: mediaUri('titles', 'subs_eng.srt'),
              label: title,
            ),
        ],
      ),
    );
    await player.until('playing', (it) => it.clock.playing);
    final files = _tracks(player).where((it) => it.ref.type == TrackType.text);
    final read = {
      for (final (index, it) in files.indexed)
        titles.keys.elementAt(index): (
          it.language,
          it.flags.difference({TrackFlag.external}),
        ),
    };
    for (final MapEntry(key: title, value: (language, flags))
        in titles.entries) {
      expect(read[title]?.$1, language, reason: title);
      expect(read[title]?.$2, flags, reason: title);
    }
  });
}

/// The tracks as they were told last.
List<TrackInfo> _tracks(Harness player) =>
    player.said.whereType<TracksChanged>().last.tracks;

TrackInfo? _selected(Harness player, TrackType type) =>
    _tracks(player)
        .where((it) => it.ref.type == type && it.selected)
        .firstOrNull;

/// Waits until the track of [type] that plays is in [language]; null is none.
Future<void> _untilSelected(
  Harness player,
  TrackType type,
  String? language,
) async {
  await waitUntil(
    () => _selected(player, type)?.language == language,
    orSay: () =>
        'not ${type.name} $language: ${_tracks(player).map(_line).join('; ')}',
  );
}

String _line(TrackInfo it) => [
  it.ref.id,
  '"${it.label}"',
  ?it.language,
  if (it.height != null) '${it.height} lines',
  for (final flag in it.flags) flag.name,
  if (it.selected) 'selected',
].join(' ');

RemoteSource _ladder(String tag) => RemoteSource(
  uri: mediaUri(tag, 'hls/master.m3u8'),
  mediaType: MediaType.hls,
);
