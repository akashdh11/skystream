// What a film on mpv can be told: its tracks, its subtitles, its quality, the
// drag on the seek bar, and the settings that only mpv has.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/mpv_choices_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';
import 'support/shelf.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();
const _second = Duration(seconds: 1);

extension on Rig {
  List<TrackInfo> get tracks =>
      heard.whereType<TracksChanged>().lastOrNull?.tracks ?? const [];

  /// What of them plays: `v:1 a:2`.
  String get chosen =>
      tracks.where((it) => it.selected).map((it) => it.ref.id).join(' ');

  CuesChanged? get _cues => heard.whereType<CuesChanged>().lastOrNull;
  String get line => (_cues?.cues ?? const []).map((it) => it.text).join('|');
  String get second =>
      (_cues?.secondaryCues ?? const []).map((it) => it.text).join('|');

  Future<void> select(TrackType type, String id) =>
      engine.selectTrack(TrackRef(type, id));

  Future<void> untilChosen(String chosen) =>
      until('$chosen plays', () => this.chosen == chosen);
}

void main() {
  startDeviceTests();

  tearDown(() => _diagnostics.sendAllToMpv(false));

  Future<Rig> open(
    WidgetTester tester,
    PlaybackSource source, {
    Duration? start,
    TrackPreferences wishes = const TrackPreferences(),
  }) async {
    expect(await _diagnostics.sendAllToMpv(true), isTrue);
    final rig = Rig();
    await rig.show(tester);
    await rig.engine.open(
      source,
      start: start,
      budget: deviceBudget,
      preferences: wishes,
    );
    await rig.playsOn();
    expect(rig.now.route, 'mpv');
    // It plays behind a hidden layer too.
    await waitUntil('its picture is seen', () async {
      await _diagnostics.watchPictures();
      return (await _diagnostics.pictures())!.picture;
    });
    return rig;
  }

  testWidgets(
    'A13: the sound and the subtitles follow the wishes, and then the '
    'viewer',
    (tester) async {
      final origin = await Origin.start('a13');
      final rig = await open(
        tester,
        origin.film('prog.mkv'),
        start: _second * 60,
        wishes: const TrackPreferences(
          audioLanguages: ['ja'],
          subtitleLanguages: ['es'],
        ),
      );
      expect(rig.chosen, 'v:1 a:2 t:2');
      await rig.until('a line shows', () => rig.line.isNotEmpty);
      final spanish = rig.line;

      await rig.select(TrackType.text, 't:1');
      await rig.untilChosen('v:1 a:2 t:1');
      await rig.engine.selectSecondarySubtitle(
        const TrackRef(TrackType.text, 't:2'),
      );
      await rig.until(
        'two lines show',
        () => rig.line.isNotEmpty && rig.second.isNotEmpty,
      );
      expect(rig.line, isNot(rig.second));
      debugPrint('MPV $spanish / ${rig.line} / ${rig.second}');

      await rig.select(TrackType.text, TrackRef.offId);
      await rig.engine.selectSecondarySubtitle(null);
      await rig.select(TrackType.audio, 'a:1');
      await rig.untilChosen('v:1 a:1');
      await rig.until(
        'no line is left',
        () => '${rig.line}${rig.second}' == '',
      );

      // As fast as somebody can press.
      for (var i = 0; i < 21; i++) {
        await rig.select(TrackType.audio, i.isEven ? 'a:2' : 'a:1');
      }
      await rig.untilChosen('v:1 a:2');
      await rig.playsOn();
      expect(rig.failures, isEmpty);
    },
  );

  testWidgets('a commentary is no sound to begin with', (tester) async {
    final origin = await Origin.start('flags');
    final rig = await open(
      tester,
      origin.film('accept/flags.mkv'),
      wishes: const TrackPreferences(
        audioLanguages: ['en'],
        subtitles: SubtitleSelection.forcedOnly,
      ),
    );
    expect(rig.chosen, 'v:1 a:2 t:1');
    TrackInfo track(String id) =>
        rig.tracks.singleWhere((it) => it.ref.id == id);
    expect(track('a:1').flags, contains(TrackFlag.commentary));
    expect(track('t:1').flags, contains(TrackFlag.forced));
  });

  group('beside a film:', () {
    ExternalSubtitle beside(Origin origin, String path, [String? language]) =>
        ExternalSubtitle(uri: origin.media(path), language: language);

    testWidgets('a file shows, one that is none does no harm', (tester) async {
      final origin = await Origin.start('beside');
      final rig = await open(
        tester,
        RemoteSource(
          uri: origin.media('dash/manifest.mpd'),
          mediaType: MediaType.dash,
          subtitles: [
            beside(origin, 'subs_eng.srt', 'en'),
            beside(origin, 'subs_spa.srt', 'es'),
          ],
        ),
      );
      Future<int> files() async => (await origin.requests())
          .where((it) => it.path.endsWith('.srt'))
          .length;
      expect(await files(), 0, reason: 'nobody has chosen one');
      expect(rig.tracks.where((it) => it.ref.type == TrackType.text).length, 2);
      final id = rig.tracks.singleWhere((it) => it.language == 'es').ref.id;
      await rig.select(TrackType.text, id);
      await rig.until('a line shows', () => rig.line.isNotEmpty);
      expect(await files(), 1);

      final engine = rig.engine;
      expect(await engine.addSubtitle(beside(origin, 'nothing.srt')), isFalse);
      expect(
        await engine.addSubtitle(beside(origin, 'hls/master.m3u8')),
        isFalse,
      );
      expect(rig.chosen, endsWith(id));
      expect(
        await engine.addSubtitle(beside(origin, 'accept/subs_cp1251.srt')),
        isTrue,
      );
      expect(rig.chosen, isNot(endsWith(id)));
      await rig.until(
        'it shows Russian',
        () => rig.line.contains(RegExp('[А-Яа-я]')),
      );
      expect(rig.failures, isEmpty);
    });

    testWidgets('mpv draws what only it can', (tester) async {
      final origin = await Origin.start('styled');
      final rig = await open(
        tester,
        origin.film('accept/ass.mkv'),
        wishes: const TrackPreferences(subtitleLanguages: ['en']),
      );
      expect(rig.chosen, 'v:1 a:1 t:1');
      await rig.playsOn(seconds: 4);
      expect(
        rig.heard.whereType<CuesChanged>().expand((it) => it.cues),
        isEmpty,
      );
      await rig.engine.setSubtitleStyle(
        const SubtitleStyle(assRendering: AssRendering.appStyle),
      );
      await rig.until('a line shows', () => rig.line.isNotEmpty);

      await rig.open(origin.film('accept/pgs.mkv'));
      await rig.playsOn();
      final before = rig.heard.length;
      await rig.select(TrackType.text, 't:1');
      await rig.untilChosen('v:1 a:1 t:1');
      await rig.playsOn(seconds: 4);
      final lines = rig.heard.skip(before).whereType<CuesChanged>();
      expect(lines.expand((it) => it.cues), isEmpty);
      expect(rig.failures, isEmpty);
    });

    // What mpv has drawn nobody hears of: the pictures of the screen show it. In
    // the styled film a sign stays where the file has it, and a line of dialogue
    // at the left keeps clear. The picture is as wide as the window is.
    testWidgets('subtitles keep clear of what covers a side', (tester) async {
      final origin = await Origin.start('room');
      final rig = await open(
        tester,
        origin.film('accept/ass.mkv'),
        wishes: const TrackPreferences(subtitleLanguages: ['en']),
      );
      Future<void> look(String name, Duration at) async {
        await rig.engine.pause();
        await rig.seekAndLand(at);
        for (final (side, left, right) in [
          ('free', 0.0, 0.0),
          ('left', 0.35, 0.0),
          ('right', 0.0, 0.35),
        ]) {
          await rig.engine.setSubtitleInsets(
            leftFraction: left,
            rightFraction: right,
          );
          await Future<void>.delayed(_second);
          // For a script beside this test.
          // ignore: avoid_print
          print('HOST picture room $name $side');
          await Future<void>.delayed(_second * 2);
        }
      }

      await look('sign', _second * 5);
      await look('line', _second * 12);
      await rig.engine.setSubtitleInsets();
      await rig.open(origin.film('accept/pgs.mkv'));
      await rig.playsOn();
      await rig.select(TrackType.text, 't:1');
      await rig.untilChosen('v:1 a:1 t:1');
      await look('pictures', _second * 3.5);
      expect(rig.failures, isEmpty);
    });
  });

  testWidgets(
    'a quality is chosen, and the best one that may be is the first',
    (tester) async {
      final origin = await Origin.start('quality');
      final film = RemoteSource(
        uri: origin.media('dash/manifest.mpd'),
        mediaType: MediaType.dash,
      );
      final rig = await open(tester, film);
      expect(rig.now.videoHeight, 1080);
      for (final height in [480, 720]) {
        final rung = rig.tracks.singleWhere((it) => it.height == height);
        final watch = Stopwatch()..start();
        await rig.engine.selectTrack(rung.ref);
        await rig.until(
          '$height lines show',
          () => rig.now.videoHeight == height,
        );
        debugPrint('MPV $height lines after ${watch.elapsedMilliseconds} ms');
        await rig.playsOn();
      }
      await rig.engine.selectTrack(const TrackRef.auto(TrackType.video));
      await rig.until('the best is back', () => rig.now.videoHeight == 1080);

      await rig.engine.open(
        film,
        budget: deviceBudget,
        preferences: const TrackPreferences(maxVideoHeight: 720),
      );
      await rig.until('it opens', () => rig.now.state == PlaybackState.opening);
      await rig.playsOn();
      expect(rig.now.videoHeight, 720);
      expect(rig.failures, isEmpty);
    },
  );

  // mpv reads a film in parts once more for a new quality, but not while a
  // subtitle of its own plays. The film jumped to where the loaded part ends.
  testWidgets('another quality comes where the film is, with its subtitle on', (
    tester,
  ) async {
    final origin = await Origin.start('lines');
    final film = RemoteSource(
      uri: origin.media('formats/lines/manifest.mpd'),
      mediaType: MediaType.dash,
    );
    final rig = await open(
      tester,
      film,
      wishes: const TrackPreferences(
        maxVideoHeight: 480,
        subtitleLanguages: ['es'],
      ),
    );
    await rig.until('a line shows', () => rig.line.startsWith('Line'));
    Future<void> loads() => rig.until(
      'much of it is loaded',
      () => rig.now.buffered > rig.place + _second * 30,
    );
    for (final height in [720, 480]) {
      await loads();
      final from = rig.place;
      final rung = rig.tracks.singleWhere((it) => it.height == height);
      await rig.engine.selectTrack(rung.ref);
      await rig.until(
        '$height lines show',
        () => rig.now.videoHeight == height,
      );
      await rig.playsOn();
      debugPrint('MPV $height lines, from $from to ${rig.place}');
      expect(rig.place, lessThan(from + _second * 10));
      await rig.until('a line shows', () => rig.line.startsWith('Line'));
    }

    await loads();
    final from = rig.place;
    await rig.engine.selectSecondarySubtitle(
      rig.tracks.singleWhere((it) => it.language == 'fr').ref,
    );
    await rig.until(
      'a line shows beside it',
      () => rig.second.startsWith('Ligne') && rig.line.startsWith('Line'),
    );
    debugPrint('MPV two subtitles, from $from to ${rig.place}');
    expect(rig.place, lessThan(from + _second * 10));
    expect(rig.failures, isEmpty);
  });

  // Its times begin at 100 s. FFmpeg took that from the lines alone, so they
  // counted as far behind, and after ten quiet seconds they all went at once.
  testWidgets('the lines go on behind a silence in a film cut from another', (
    tester,
  ) async {
    final origin = await Origin.start('later');
    final rig = await open(
      tester,
      RemoteSource(
        uri: origin.media('formats/later/manifest.mpd'),
        mediaType: MediaType.dash,
      ),
      wishes: const TrackPreferences(subtitleLanguages: ['es']),
    );
    await rig.until('it is behind it', () => rig.place > _second * 25);
    final lines = {
      for (final it in rig.heard.whereType<CuesChanged>())
        for (final cue in it.cues) int.parse(cue.text.split(' ').last),
    };
    debugPrint('MPV later, lines $lines');
    expect(lines, [0, 1, 2, 3, 9, 10, 11, 12]);
    // FFmpeg looked for them 100 s behind each place that is jumped to.
    for (final place in [_second * 5, _second * 33]) {
      await rig.seekAndLand(place);
      await rig.until(
        'the line of $place shows',
        () => rig.line == 'Line ${rig.place.inSeconds ~/ 2}',
        limit: _second * 4,
      );
    }
    expect(rig.failures, isEmpty);
  });

  // MPEG-2 is for mpv, which reads the list for itself. It took such a one for a
  // web page.
  testWidgets('a list that a script sends as a web page plays', (tester) async {
    final origin = await Origin.start('webpage');
    final shelf = await Shelf.open();
    final parts = [
      for (var i = 0; i < 10; i++)
        '#EXTINF:6,\r\n${origin.media('formats/mpeg2_ts/seg00$i.ts')}\r\n',
    ];
    final rig = Rig();
    await rig.show(tester);
    await rig.open(
      RemoteSource(
        uri: shelf.put(
          'film',
          type: ContentType.html,
          text:
              '\u{FEFF}\r\n\r\n#EXTM3U\r\n#EXT-X-TARGETDURATION:6\r\n'
              '${parts.join()}#EXT-X-ENDLIST\r\n',
        ),
        mediaType: MediaType.hls,
      ),
    );
    await rig.playsOn(seconds: 5);
    debugPrint('MPV web page, on ${rig.now.route}, asked ${shelf.asked}');
    expect(rig.now.route, 'mpv');
    expect(rig.now.duration.inMilliseconds, closeTo(60000, 100));
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
  });

  // AVPlayer doesn't take HEVC from a transport stream, so mpv plays it.
  group('HLS with lines in parts:', () {
    RemoteSource film(Origin origin) => RemoteSource(
      uri: origin.media('formats/hevc_lines/master.m3u8'),
      mediaType: MediaType.hls,
    );

    // The film's own clock begins at 1.4 s, and the lines say so. FFmpeg n8.1.4
    // took no notice, and they came as much too early.
    testWidgets('each comes in its time', (tester) async {
      final origin = await Origin.start('hlslines');
      final rig = await open(
        tester,
        film(origin),
        wishes: const TrackPreferences(subtitleLanguages: ['es']),
      );
      final late = <int>[];
      rig.engine.events.listen((it) {
        if (it case CuesChanged(:final cues) when cues.isNotEmpty) {
          final number = int.parse(cues.last.text.split(' ').last);
          late.add(rig.place.inMilliseconds - number * 1500);
        }
      });
      for (final place in [null, _second * 40, _second * 10]) {
        if (place != null) await rig.seekAndLand(place);
        late.clear();
        await rig.playsOn(seconds: 6);
        debugPrint('MPV lines behind $place, late by $late ms');
        expect(late, hasLength(greaterThan(2)));
        // Behind a seek the first one may have begun already. It is a second long.
        expect(late, everyElement(inInclusiveRange(-250, 1100)));
      }
      expect(rig.failures, isEmpty);
    });

    // mpv reads the film again from its beginning then, and FFmpeg n8.1.4 took
    // no seek to it: the film ended, or jumped.
    testWidgets('one is chosen in the first second', (tester) async {
      final origin = await Origin.start('hlspick');
      expect(await _diagnostics.sendAllToMpv(true), isTrue);
      final rig = Rig();
      await rig.show(tester);
      await rig.open(film(origin));
      await rig.until('it plays', () => rig.plays && rig.now.route == 'mpv');
      final from = rig.place;
      expect(from, lessThan(_second * 3));
      await rig.engine.selectTrack(
        rig.tracks.singleWhere((it) => it.language == 'es').ref,
      );
      await rig.until('a line shows', () => rig.line.startsWith('Line'));
      await rig.playsOn(seconds: 4);
      expect(rig.place, lessThan(from + _second * 12));
      expect(rig.failures, isEmpty);
    });
  });

  testWidgets('a drag shows its way, and ends where it is let go', (
    tester,
  ) async {
    final origin = await Origin.start('drag');
    final rig = await open(tester, origin.film('prog.mkv'));
    await rig.engine.setScrubbing(true);
    var to = Duration.zero;
    for (var i = 0; i < 100; i++) {
      to = Duration(milliseconds: 100000 + 2330 * i);
      await rig.engine.seekTo(to, mode: SeekMode.keyframe);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(rig.now.state, isNot(PlaybackState.opening));
    }
    final watch = Stopwatch()..start();
    await rig.engine.setScrubbing(false);
    await rig.until('it stands there', () => rig.isReady);
    debugPrint('MPV let go: ${watch.elapsedMilliseconds} ms');
    expect(rig.place, closeToTime(to, const Duration(milliseconds: 700)));
    await rig.playsOn();
    expect(rig.failures, isEmpty);
  });

  testWidgets('one picture after another, and back', (tester) async {
    final origin = await Origin.start('steps');
    final rig = await open(
      tester,
      origin.film('prog.mkv'),
      start: _second * 30,
    );
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused && rig.isReady);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final at = rig.place;
    Future<void> goes(int steps, {required bool backward}) async {
      for (var i = 0; i < steps; i++) {
        final before = rig.place;
        await rig.engine.frameStep(backward: backward);
        await rig.until('another picture', () => rig.place != before);
      }
    }

    await goes(5, backward: false);
    final ahead = (rig.place - at).inMilliseconds;
    await goes(5, backward: true);
    final back = (rig.place - at).inMilliseconds;
    debugPrint('MPV 5 pictures on: $ahead ms, and back: $back ms');
    expect(ahead, inInclusiveRange(100, 260));
    expect(back.abs(), lessThan(60));
    expect(rig.now.paused, isTrue);
  });

  testWidgets('every speed is the speed it says', (tester) async {
    final origin = await Origin.start('speeds');
    // Without a decoder in hardware a large picture is too slow for more.
    final film = isSimulator ? 'accept/samples/vobsub.mkv' : 'prog.mkv';
    final rig = await open(tester, origin.film(film));
    for (final rate in [2.0, 4.0, 0.5, 1.0]) {
      await rig.engine.setRate(rate);
      await rig.playsOn();
      final (from, watch) = (rig.place, Stopwatch()..start());
      await Future<void>.delayed(_second * 3);
      final went =
          (rig.place - from).inMilliseconds / watch.elapsedMilliseconds;
      debugPrint('MPV $rate: went at ${went.toStringAsFixed(3)}');
      expect(went, closeTo(rate, rate * 0.08));
    }
    expect(rig.failures, isEmpty);
  });

  testWidgets('its settings, its size and its numbers', (tester) async {
    final origin = await Origin.start('settings');
    final rig = await open(tester, origin.film('prog.mkv'));
    final (place, before) = (rig.place, rig.heard.length);
    await rig.engine.setDelays(
      audio: const Duration(milliseconds: 120),
      subtitles: const Duration(milliseconds: -300),
    );
    await rig.engine.setVolume(0.4);
    for (final options in [
      const EngineOptions(decoderMode: DecoderMode.swPlusHw),
      const EngineOptions(),
      const EngineOptions(
        compressor: AudioCompressor(thresholdDb: -30, ratio: 4, makeupDb: 10),
      ),
      const EngineOptions(deinterlace: DeinterlaceMode.on),
      const EngineOptions(),
    ]) {
      await rig.engine.configure(options);
      await rig.playsOn();
    }
    expect(rig.place, greaterThan(place));
    expect(rig.since(before), isNot(contains(PlaybackState.opening)));
    expect(rig.now.volume, 0.4);
    final sizes = rig.heard.whereType<VideoSizeChanged>();
    expect([for (final it in sizes) (it.width, it.height)], [(1920, 1080)]);
    await rig.until('six seconds of it', () => rig.place > _second * 6);
    await rig.engine.stats();
    await Future<void>.delayed(_second);
    final stats = await rig.engine.stats();
    debugPrint('MPV $stats');
    expect(stats.renderedFrames, greaterThan(100));
    expect(stats.videoDecoder, contains('h264'));
    expect(stats.audioDecoder, contains('aac'));
    expect('$stats', isNot(contains('127.0.0.1')));
    expect(rig.failures, isEmpty);

    await rig.open(origin.film('anamorphic.mp4'));
    await rig.until('it is wider', () => rig.now.videoWidth == 2560);
    expect(rig.now.videoHeight, 1080);
  });
}
