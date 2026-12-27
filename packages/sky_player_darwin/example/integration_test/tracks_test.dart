// The tracks of a film, the choice among them, and the text subtitles in it: that
// each line shows when it is due, and none when it isn't.
//
// Serve the media from the repository's root, with `tool/qoe/mkaccept.sh`'s set
// among them:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/tracks_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

const _noText = TrackRef.off(TrackType.text);

/// `prog.mkv` says "ENG cue n at mm:ss" for three seconds, every four seconds from
/// 0:00 on, and the same in Spanish.
Duration _startOf(int cue) => _second * (4 * (cue - 1));

/// What the engine has had the app show, and where the film was then.
final class _Lines {
  _Lines(this._rig) {
    _rig.engine.events.listen((event) {
      if (event is CuesChanged) all.add((place: _rig.place, event: event));
    });
  }

  final Rig _rig;
  final all = <({Duration place, CuesChanged event})>[];

  List<TextCue> get cues => all.lastOrNull?.event.cues ?? const [];
  List<TextCue> get second => all.lastOrNull?.event.secondaryCues ?? const [];

  bool shows(String text) => cues.any((it) => it.text.startsWith(text));

  /// Where the film is when a line that begins with [text] comes, or when it
  /// goes. The film is paused there: while it plays, the engine's own renderer
  /// says its place four times a second only, and a pause tells the truth.
  Future<Duration> pausedWhen(String text, {required bool isGone}) async {
    final paused = Completer<void>();
    final listening = _rig.engine.events.listen((event) {
      if (event is! CuesChanged || paused.isCompleted) return;
      if (event.cues.any((it) => it.text.startsWith(text)) != isGone) {
        paused.complete(_rig.engine.pause());
      }
    });
    await _rig.until(
      '"$text" ${isGone ? 'goes' : 'comes'}',
      () => paused.isCompleted,
    );
    await listening.cancel();
    await paused.future;
    await _rig.until('it is paused', () => _rig.now.paused && _rig.isReady);
    await Future<void>.delayed(_second);
    // Nothing comes or goes while the film stands.
    expect(shows(text), !isGone);
    // The player said the place at once, by a clock that may have been silent
    // for a quarter of a second. It says it again with any other news.
    final told = _rig.heard.length;
    await _rig.engine.setVolume(_rig.now.volume > 0.5 ? 0.4 : 0.6);
    await _rig.until(
      'the player says the place again',
      () => _rig.heard.skip(told).any((it) => it is PlayerSnapshot),
    );
    return _rig.place;
  }
}

extension on Rig {
  List<TrackInfo> tracksOf(TrackType type) => [
    for (final track in engine.tracks)
      if (track.ref.type == type) track,
  ];

  String? playing(TrackType type) =>
      tracksOf(type).where((it) => it.selected).map((it) => it.ref.id).join();

  Future<void> choose(TrackType type, int place) =>
      engine.selectTrack(tracksOf(type)[place].ref);
}

void main() {
  startDeviceTests();

  testWidgets('each track is listed once, with its name and its flags', (
    tester,
  ) async {
    final origin = await Origin.start('list');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('accept/flags.mkv'));
    await rig.playsOn();
    expect(
      [
        for (final it in rig.engine.tracks)
          [it.ref.id, it.label, it.language, it.flags],
      ],
      [
        [
          'a:1',
          'Commentary',
          'eng',
          {TrackFlag.commentary},
        ],
        [
          'a:2',
          'Film',
          'eng',
          {TrackFlag.isDefault},
        ],
        ['a:3', 'Film', 'jpn', <TrackFlag>{}],
        [
          't:4',
          'English',
          'eng',
          {TrackFlag.forced},
        ],
        ['t:5', 'English', 'eng', <TrackFlag>{}],
        [
          't:6',
          'Spanish',
          'spa',
          {TrackFlag.isDefault},
        ],
      ],
    );
    expect(rig.engine.tracks.map((it) => it.codec), [
      ...['aac', 'aac', 'aac'],
      ...['subrip', 'subrip', 'subrip'],
    ]);
    expect(rig.tracksOf(TrackType.audio).map((it) => it.channels), [2, 2, 2]);
    // Nobody hears of a list that is the same as before.
    final lists = rig.heard.whereType<TracksChanged>().toList();
    for (var n = 1; n < lists.length; n++) {
      expect(lists[n], isNot(lists[n - 1]));
    }
    expect(rig.failures, isEmpty);
  });

  testWidgets('a film opens with the tracks that the viewer prefers', (
    tester,
  ) async {
    final origin = await Origin.start('choice');
    final rig = Rig();
    await rig.show(tester);
    final lines = _Lines(rig);
    for (final (preferences, sound, text, line) in [
      (const TrackPreferences(), 'a:2', 't:6', 'SPA cue 1'),
      (
        const TrackPreferences(
          audioLanguages: ['ja', 'en'],
          subtitleLanguages: ['en'],
        ),
        'a:3',
        't:5',
        'ENG cue 1',
      ),
      (
        const TrackPreferences(
          audioLanguages: ['en'],
          subtitles: SubtitleSelection.forcedOnly,
        ),
        'a:2',
        't:4',
        'FORCED cue 1',
      ),
      (
        const TrackPreferences(
          audioLanguages: ['ja'],
          subtitles: SubtitleSelection.forcedOnly,
        ),
        'a:3',
        '',
        null,
      ),
      (
        const TrackPreferences(
          subtitleLanguages: ['en'],
          subtitles: SubtitleSelection.off,
        ),
        'a:2',
        '',
        null,
      ),
    ]) {
      final before = lines.all.length;
      await rig.engine.open(
        origin.film('accept/flags.mkv'),
        budget: deviceBudget,
        preferences: preferences,
      );
      await rig.until('it opens', () => rig.now.state == .opening);
      await rig.playsOn();
      expect(rig.playing(TrackType.audio), sound, reason: '$preferences');
      expect(rig.playing(TrackType.text), text, reason: '$preferences');
      await rig.until('it is at 3 s', () => rig.place > _second * 3);
      // Nothing of another track, nor of the film before.
      final shown = {
        for (final it in lines.all.skip(before))
          for (final cue in it.event.cues) cue.text,
      };
      if (line == null) {
        expect(shown, isEmpty);
      } else {
        expect(shown.first, startsWith(line));
        final language = line.split(' ').first;
        expect(shown, everyElement(startsWith(language)));
      }
    }
    // The signs in the language of the sound that plays now.
    await rig.engine.open(
      origin.film('accept/flags.mkv'),
      budget: deviceBudget,
      preferences: const TrackPreferences(
        audioLanguages: ['ja'],
        subtitles: SubtitleSelection.forcedOnly,
      ),
    );
    await rig.until('it opens', () => rig.now.state == .opening);
    await rig.playsOn();
    await rig.choose(TrackType.audio, 1);
    await rig.until(
      'the English signs are on',
      () => rig.playing(TrackType.text) == 't:4',
    );
    expect(rig.playing(TrackType.audio), 'a:2');
    expect(rig.failures, isEmpty);
  });

  // For another sound AetherEngine opens a film anew. One whose server sends it
  // only from its start would begin again, so there the sound stays.
  testWidgets('a film that only comes from its start outlives another sound', (
    tester,
  ) async {
    final origin = await Origin.start('onesound');
    await origin.tell('host', {'norange': 1});
    final rig = Rig();
    await rig.show(tester);
    await rig.engine.open(
      origin.film('accept/flags.mkv'),
      budget: deviceBudget,
      preferences: const TrackPreferences(audioLanguages: ['ja']),
    );
    await rig.playsOn(seconds: 4);
    expect(rig.now.isSeekable, isFalse);
    final (place, sound) = (rig.place, rig.playing(TrackType.audio));
    await rig.choose(TrackType.audio, 1);
    await rig.playsOn(seconds: 3);
    final now = rig.playing(TrackType.audio);
    debugPrint('TRACKS ${rig.now.route}, only from its start: $sound to $now');
    expect(rig.place, greaterThan(place));
    expect(now, rig.now.route == 'mpv' ? 'a:2' : anyOf(sound, 'a:2'));
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
  });

  testWidgets('a line shows when it is due, at any speed', (tester) async {
    final origin = await Origin.start('due');
    final rig = Rig();
    await rig.show(tester);
    final lines = _Lines(rig);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    for (final rate in [1.0, 2.0, 0.5]) {
      await rig.engine.setRate(rate);
      for (final (delay, cue) in [(0, 7), (2, 12), (-2, 17)]) {
        if (rate == 0.5 && delay != 0) continue;
        await rig.engine.setDelays(subtitles: _second * delay);
        final due = _startOf(cue) + _second * delay;
        await rig.seekAndLand(due - _second * 2);
        for (final (isGone, at) in [(false, due), (true, due + _second * 3)]) {
          await rig.engine.play();
          final place = await lines.pausedWhen('ENG cue $cue ', isGone: isGone);
          final late = (place - at).inMilliseconds;
          debugPrint('TRACKS $rate, $delay s later, gone $isGone: $late ms');
          // The pause itself takes some time too.
          expect(late, inInclusiveRange(-30, 150 * (rate < 1 ? 1 : rate)));
        }
        await rig.engine.play();
      }
    }
    expect(rig.failures, isEmpty);
  });

  testWidgets('a pause, a seek and "off" leave the right line', (tester) async {
    final origin = await Origin.start('stand');
    final rig = Rig();
    await rig.show(tester);
    final lines = _Lines(rig);
    // Opened in a pause, in the midst of a line.
    await rig.open(
      origin.film('prog.mkv'),
      start: _startOf(7) + _second,
      autoPlay: false,
    );
    await rig.until('the line is there', () => lines.shows('ENG cue 7 '));
    await rig.engine.play();
    await rig.playsOn();
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused && rig.isReady);
    // A line lasts for three seconds.
    final before = lines.all.length;
    await Future<void>.delayed(_second * 4);
    expect(lines.shows('ENG cue 7 '), isTrue);
    expect(lines.all, hasLength(before));

    // To the midst of another one, and into a gap.
    await rig.seekAndLand(_startOf(26) + _second);
    await rig.until('its line is there', () => lines.shows('ENG cue 26 '));
    await rig.seekAndLand(_startOf(41) - _second ~/ 2);
    await Future<void>.delayed(_second);
    expect(lines.cues, isEmpty);
    expect(lines.all.skip(before).where((it) => it.event.cues.isNotEmpty), [
      predicate<({Duration place, CuesChanged event})>(
        (it) => it.event.cues.single.text.startsWith('ENG cue 26 '),
      ),
    ]);

    await rig.engine.play();
    await rig.until('it plays on', () => lines.shows('ENG cue 41 '));
    await rig.playsOn();
    final beforeSeek = lines.all.length;
    await rig.seekAndLand(_startOf(61) - _second ~/ 2);
    await rig.until('the new line', () => lines.shows('ENG cue 61 '));
    expect(
      [
        for (final it in lines.all.skip(beforeSeek))
          for (final cue in it.event.cues) cue.text,
      ],
      ['ENG cue 61 at 04:00'],
    );
    // The old one went at once, and not when the seek had landed.
    expect(lines.all[beforeSeek].event.cues, isEmpty);

    await rig.engine.selectTrack(_noText);
    await rig.until('the line is gone', () => lines.cues.isEmpty);
    expect(rig.playing(TrackType.text), '');
    final off = lines.all.length;
    await rig.playsOn(seconds: 5);
    expect(lines.all, hasLength(off));
    await rig.seekAndLand(_startOf(71) + _second);
    await rig.choose(TrackType.text, 1);
    await rig.until('Spanish shows', () => lines.shows('SPA cue 7'));
    expect(rig.playing(TrackType.text), 't:4');
    await rig.engine.selectTrack(const TrackRef.auto(TrackType.text));
    await rig.until('its default again', () => lines.shows('ENG cue 7'));
    expect(rig.failures, isEmpty);
  });

  testWidgets('what the viewer has chosen holds', (tester) async {
    final origin = await Origin.start('holds');
    final rig = Rig();
    await rig.show(tester);
    final lines = _Lines(rig);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    expect(rig.playing(TrackType.audio), 'a:1');

    /// Spanish above, English below, both of the same cue.
    Future<void> bothShow(String when) async {
      String number(List<TextCue> cues) =>
          RegExp(r'cue (\d+)').firstMatch(cues.single.text)!.group(1)!;
      final from = lines.all.length;
      await rig.until(
        'both show $when',
        () => lines.all.skip(from).any((it) {
          final CuesChanged(:cues, :secondaryCues) = it.event;
          return cues.length == 1 &&
              secondaryCues.length == 1 &&
              cues.single.text.startsWith('SPA') &&
              secondaryCues.single.text.startsWith('ENG') &&
              number(cues) == number(secondaryCues);
        }),
      );
    }

    await rig.choose(TrackType.text, 1);
    await rig.engine.selectSecondarySubtitle(
      rig.tracksOf(TrackType.text).first.ref,
    );
    await bothShow('at first');
    // The second one isn't what plays.
    expect(rig.playing(TrackType.text), 't:4');

    Future<void> atItsPlace(String what, Future<void> Function() change) async {
      final (place, before) = (rig.place, rig.heard.length);
      final shown = lines.all.length;
      final clock = Stopwatch()..start();
      await change();
      await Future<void>.delayed(_second * 2);
      await rig.until('$what is through', () => rig.plays);
      final lost = place + clock.elapsed - rig.place;
      debugPrint(
        'TRACKS $what: ${lost.inMilliseconds} ms lost, '
        '${rig.since(before).map((it) => it.name)}',
      );
      expect(rig.since(before), isNot(contains(PlaybackState.opening)));
      // About a third of a second is what it takes.
      expect(lost, closeToTime(Duration.zero, _second * 2));
      await bothShow('after $what');
      // The engine's clock says 0:00 in between.
      expect(
        lines.all
            .skip(shown)
            .expand((it) => it.event.cues)
            .where((it) => it.text.startsWith('SPA cue 1 ')),
        isEmpty,
      );
      expect(rig.playing(TrackType.audio), 'a:2');
      expect(rig.playing(TrackType.text), 't:4');
    }

    await rig.seekAndLand(_second * 100);
    await rig.playsOn();
    await atItsPlace('another sound', () => rig.choose(TrackType.audio, 1));
    await atItsPlace(
      'a delay of the sound',
      () => rig.engine.setDelays(audio: const Duration(milliseconds: 150)),
    );

    await rig.engine.selectSecondarySubtitle(null);
    await rig.until('one shows alone', () {
      return lines.cues.isNotEmpty && lines.second.isEmpty;
    });

    // The next film begins without all that.
    await rig.open(origin.film('accept/flags.mkv'));
    await rig.until('the next one opens', () => rig.now.state == .opening);
    final next = lines.all.length;
    await rig.playsOn();
    expect(rig.playing(TrackType.audio), 'a:2');
    expect(rig.playing(TrackType.text), 't:6');
    await rig.until('its line shows', () => lines.shows('SPA cue 1'));
    expect(
      lines.all.skip(next).every((it) => it.event.secondaryCues.isEmpty),
      isTrue,
    );
    expect(rig.failures, isEmpty);
  });

  testWidgets('a choice made while the server is away holds', (tester) async {
    final origin = await Origin.start('away');
    final rig = Rig();
    await rig.show(tester);
    final lines = _Lines(rig);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    final heard = rig.heard.length;
    final asked = (await origin.requests()).length;
    await origin.tell('drop', {'secs': 10});
    await rig.choose(TrackType.text, 1);
    // For this the film is opened anew, which fails now.
    await rig.choose(TrackType.audio, 1);
    await rig.engine.seekTo(_second * 401);
    await rig.playsOn(limit: _second * 50);
    final requests = (await origin.requests()).skip(asked);
    debugPrint(
      'TRACKS away: ${rig.since(heard).map((it) => it.name).toList()}, '
      '${rig.failures.map((it) => it.recoverable).toList()}, '
      '${requests.map((it) => '${it.status} ${it.range}').toList()}',
    );
    expect(rig.playing(TrackType.audio), 'a:2');
    expect(rig.playing(TrackType.text), 't:4');
    await rig.until('a Spanish line', () => lines.shows('SPA cue 10'));
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
  });

  testWidgets('styled subtitles show in the style of the app', (tester) async {
    final origin = await Origin.start('ass');
    final rig = Rig();
    await rig.show(tester);
    final lines = _Lines(rig);
    await rig.engine.setSubtitleStyle(
      const SubtitleStyle(assRendering: AssRendering.appStyle),
    );
    // The track isn't its film's default, so nobody shows it unasked.
    await rig.engine.open(
      origin.film('accept/ass.mkv'),
      budget: deviceBudget,
      preferences: const TrackPreferences(subtitleLanguages: ['en']),
    );
    for (final (isGone, at) in [(false, 2000), (true, 8000)]) {
      await rig.engine.play();
      final place = await lines.pausedWhen('Styled line one', isGone: isGone);
      expect(place.inMilliseconds - at, inInclusiveRange(-30, 150));
    }
    await rig.engine.play();
    await rig.until('the second shows', () => lines.shows('Styled line two'));
    final shown = [
      for (final it in lines.all)
        if (it.event.cues.isNotEmpty) it.event.cues.single,
    ];
    expect(shown.map((it) => it.text), ['Styled line one', 'Styled line two']);
    expect(shown.first.spans.single.textArgb, 0xFFFF0000);
    expect(shown.last.spans.single.italic, isTrue);
    expect(shown.last.placement, CuePlacement.top);
    expect(rig.failures, isEmpty);
  });
}
