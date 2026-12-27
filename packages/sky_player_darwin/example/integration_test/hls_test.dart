// HLS on demand, which AVPlayer reads by itself: that it plays, takes its headers
// everywhere and nowhere else, and offers its qualities, sounds and subtitles.
//
// Serve the media from the repository's root, with `tool/qoe/mkaccept.sh`'s set
// among them, and what `tool/acceptance/formats.sh` makes:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/hls_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/doors.dart';
import 'support/films.dart';
import 'support/harness.dart';
import 'support/shelf.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();
const _second = Duration(seconds: 1);

/// Ten minutes in 1080p, 720p and 480p, with an English and a Japanese sound, and
/// with English and Spanish subtitles: "ENG cue n at mm:ss" for three seconds,
/// every four seconds from 0:00 on.
const _ladder = 'hls/master.m3u8';

/// Two minutes under one key.
const _aes = 'accept/hls_aes/index.m3u8';

/// A minute of sound alone.
const _radio = 'accept/radio/index.m3u8';

extension on Origin {
  RemoteSource stream(String path, {bool? isLive = false}) => RemoteSource(
    uri: media(path),
    mediaType: MediaType.hls,
    isLiveHint: isLive,
  );

  /// The folders that segments were asked from since [from], such as `v480`.
  Future<Set<String>> foldersAfter(int from) async => {
    for (final it in (await requests()).skip(from))
      if (it.path.contains('/seg')) it.path.split('/').reversed.elementAt(1),
  };
}

extension on Rig {
  Iterable<TrackInfo> tracks(TrackType type) =>
      heard.whereType<TracksChanged>().lastOrNull?.tracks.where(
        (it) => it.ref.type == type,
      ) ??
      const [];

  TrackInfo? selected(TrackType type) =>
      tracks(type).where((it) => it.selected).firstOrNull;

  TrackRef ref(TrackType type, String label) =>
      tracks(type).firstWhere((it) => it.label == label).ref;

  int? get height => selected(TrackType.video)?.height;

  /// What shows now, or nothing.
  String get line =>
      heard
          .whereType<CuesChanged>()
          .lastOrNull
          ?.cues
          .map((it) => it.text)
          .join('|') ??
      '';
}

/// The height that AVPlayer goes up to: it takes no more than fills its view.
/// On a Mac the window has to be in sight: behind others AVPlayer stays at the
/// least. With `HEAT_URL=-` the example's window stands above them, in a corner.
int _best(WidgetTester tester) {
  final view = tester.view.physicalSize;
  final shown = min(view.height, view.width * 9 / 16);
  return [480, 720].firstWhere((it) => it >= shown, orElse: () => 1080);
}

/// [rig]'s picture, [lines] pixels high, whatever the screen has.
Widget _picture(WidgetTester tester, Rig rig, int lines) {
  final height = lines / tester.view.devicePixelRatio;
  return Directionality(
    textDirection: TextDirection.ltr,
    child: OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      minHeight: 0,
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      child: SizedBox(
        width: height * 16 / 9,
        height: height,
        child: Builder(builder: rig.engine.buildSurface),
      ),
    ),
  );
}

Future<Rig> _open(
  WidgetTester tester,
  PlaybackSource source, {
  Duration? start,
  bool autoPlay = true,
  BufferBudget budget = deviceBudget,
  TrackPreferences preferences = const TrackPreferences(),
}) async {
  final rig = Rig();
  await rig.show(tester);
  await rig.engine.open(
    source,
    start: start,
    autoPlay: autoPlay,
    budget: budget,
    preferences: preferences,
  );
  return rig;
}

void main() {
  startDeviceTests();

  group('a film', () {
    testWidgets('plays, pauses, seeks and ends, and the next one plays', (
      tester,
    ) async {
      final origin = await Origin.start('hls');
      final rig = await _open(tester, origin.stream(_ladder));
      await rig.playsOn();
      expect(rig.now.route, 'aether.bypass');
      expect(rig.now.duration, closeToTime(_second * 600, _second));
      expect(rig.now.isSeekable, isTrue);
      expect(rig.now.isLive, isFalse);
      expect(rig.now.videoHeight, isNotNull);

      await rig.engine.pause();
      await rig.until('it stands', () => !rig.now.clock.playing);
      await rig.staysPaused(rig.place);
      await rig.seekAndLand(_second * 300);
      expect(rig.now.paused, isTrue);
      await rig.engine.play();
      await rig.playsOn();

      await rig.engine.seekTo(_second * 597);
      await rig.until('it is over', () => rig.now.state == PlaybackState.ended);
      expect(rig.place, closeToTime(_second * 600, _second));
      expect(rig.failures, isEmpty);

      final before = rig.heard.length;
      await rig.open(origin.stream(_aes));
      await rig.playsOn();
      expect(rig.since(before).last, PlaybackState.ready);
      await rig.open(origin.film('prog.mp4'));
      await rig.playsOn();
      expect(rig.now.route, isNot('aether.bypass'));
      await rig.open(origin.stream(_ladder));
      await rig.playsOn();
      expect(rig.now.route, 'aether.bypass');
      expect(rig.failures, isEmpty);
    });

    testWidgets('is as long as its picture', (tester) async {
      final origin = await Origin.start('length');
      final shelf = await Shelf.open();
      // The first [parts] of six seconds each.
      Uri list(String folder, String ending, int parts) => shelf.put(
        '$folder.m3u8',
        text: [
          '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6',
          '#EXT-X-PLAYLIST-TYPE:VOD',
          for (var i = 0; i < parts; i++)
            '#EXTINF:6.0,\n${origin.media('hls/$folder/seg00$i.$ending')}',
          '#EXT-X-ENDLIST\n',
        ].join('\n'),
      );
      final film = shelf.put(
        'film.m3u8',
        text: [
          '#EXTM3U\n#EXT-X-VERSION:4',
          '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",'
              'DEFAULT=YES,AUTOSELECT=YES,URI="${list('aud_eng', 'ts', 5)}"',
          '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",'
              'LANGUAGE="en",AUTOSELECT=YES,URI="${list('sub_eng', 'vtt', 7)}"',
          '#EXT-X-STREAM-INF:BANDWIDTH=1700000,RESOLUTION=854x480,'
              'CODECS="avc1.4d401f,mp4a.40.2",AUDIO="a",SUBTITLES="s"',
          '${list('v480', 'ts', 3)}\n',
        ].join('\n'),
      );
      final rig = await _open(
        tester,
        RemoteSource(uri: film, mediaType: MediaType.hls),
        preferences: const TrackPreferences(subtitleLanguages: ['en']),
      );
      await rig.playsOn();
      expect(rig.now.route, 'aether.bypass');
      expect(rig.now.duration, closeToTime(_second * 18, _second));
      await rig.engine.seekTo(_second * 15);
      await rig.until('it is over', () => rig.now.state == PlaybackState.ended);
      expect(rig.now.duration, closeToTime(_second * 18, _second));
      expect(rig.failures, isEmpty);
    });

    testWidgets('begins at its place, in a pause too', (tester) async {
      final origin = await Origin.start('place');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        start: _second * 200,
        autoPlay: false,
      );
      await rig.until('its picture is there', () => rig.isReady);
      await rig.staysPaused(_second * 200);
      await rig.engine.play();
      await rig.playsOn();
      expect(rig.place, closeToTime(_second * 201, _second * 2));
      final asked = await origin.requests();
      expect(asked.where((it) => it.path.endsWith('/seg000.ts')), isEmpty);
    });

    testWidgets('of many seeks the last one counts', (tester) async {
      final origin = await Origin.start('seeks');
      final rig = await _open(tester, origin.stream(_ladder));
      await rig.playsOn();
      for (final to in [50, 400, 120, 333]) {
        await rig.engine.seekTo(_second * to);
      }
      await rig.until(
        'it plays there',
        () => rig.plays && rig.place > _second * 334,
      );
      expect(rig.place, lessThan(_second * 340));
    });

    testWidgets('A05: under a key plays, and asks for the key once', (
      tester,
    ) async {
      final origin = await Origin.start('key');
      final rig = await _open(tester, origin.stream(_aes));
      await rig.playsOn(seconds: 3);
      expect(rig.now.route, 'aether.bypass');
      final asked = await origin.requests();
      expect(asked.where((it) => it.path.endsWith('key.bin')), hasLength(1));
    });

    testWidgets('that is refused fails as what it is', (tester) async {
      final origin = await Origin.start('refused');
      for (final (code, kind, told) in [
        (403, FailureKind.expired, 403),
        (404, FailureKind.network, 404),
      ]) {
        await origin.tell('status', {'code': code, 'secs': 60});
        final rig = await _open(tester, origin.stream(_ladder));
        await rig.until('it has failed', () => rig.failures.isNotEmpty);
        debugPrint('HLS $code: ${rig.failures.first}');
        expect(rig.failures.first.kind, kind);
        expect(rig.failures.first.httpStatus, told);
        expect(rig.failures.first.recoverable, isFalse);
        await rig.dispose();
      }
    });

    testWidgets('costs few requests before its first picture', (tester) async {
      for (final isLive in [false, null]) {
        final origin = await Origin.start('count');
        final clock = Stopwatch()..start();
        final rig = await _open(tester, origin.stream(_ladder, isLive: isLive));
        await rig.until('it plays', () => rig.plays);
        final asked = await origin.requests();
        final playlists = asked.where((it) => it.path.endsWith('.m3u8')).length;
        debugPrint(
          'HLS hint $isLive: picture after ${clock.elapsedMilliseconds} ms, '
          '$playlists playlists, ${asked.length} requests by then: '
          '${asked.map((it) => it.path).where((it) => it.endsWith('.m3u8'))}',
        );
        // The master, a picture and a sound, and one more picture where the
        // first is too large or too small. Without a hint a look of our own
        // at two comes before that. On an iPad it tries all three pictures.
        expect(playlists, lessThanOrEqualTo(isLive == null ? 7 : 5));
        await rig.dispose();
      }
    });
  });

  group('the quality (A03)', () {
    testWidgets('goes down on a slow line and up again on a fast one', (
      tester,
    ) async {
      final origin = await Origin.start('rate');
      await origin.tell('rate', {'kbps': 12000});
      final rig = await _open(tester, origin.stream(_ladder));
      await rig.playsOn();
      expect(rig.tracks(TrackType.video).map((it) => it.height), [
        1080,
        720,
        480,
      ]);
      final best = _best(tester);
      await rig.until('it loads the best', () => rig.height == best);
      await origin.tell('rate', {'kbps': best == 1080 ? 2500 : 1500});
      final clock = Stopwatch()..start();
      // Mostly after 7 to 9 s. Once in fifteen runs AVPlayer first took the
      // two parts to their end that were under way, and that is up to 40 s.
      await rig.until(
        'it loads less',
        () => (rig.height ?? best) < best,
        limit: _second * 45,
      );
      debugPrint('HLS A03: less after ${clock.elapsedMilliseconds} ms');
      await origin.tell('rate', {'kbps': 20000});
      await rig.until(
        'it loads the best again',
        () => rig.height == best,
        limit: _second * 60,
      );
    });

    // AVPlayer goes down to the sound there, and says nothing of it.
    testWidgets('is the sound alone where the line carries no more', (
      tester,
    ) async {
      final origin = await Origin.start('thin');
      await origin.tell('rate', {'kbps': 600});
      final door = (await Door.open(origin))..offersSoundAlone = true;
      final rig = await _open(
        tester,
        RemoteSource(uri: door.uri(_ladder), mediaType: MediaType.hls),
      );
      await rig.until('it plays', () => rig.plays, limit: _second * 60);
      await rig.playsOn(seconds: 20);
      debugPrint('HLS on a thin line: plays, height ${rig.height}');
      expect(rig.height, isNull);
      expect(rig.now.route, 'aether.bypass');
      expect(rig.failures, isEmpty);
      await origin.tell('rate', {'kbps': 20000});
      await rig.until(
        'the picture is there',
        () => rig.height != null && (rig.now.videoHeight ?? 0) > 0,
        limit: _second * 60,
      );
      await rig.playsOn(seconds: 5);
      expect(rig.now.route, 'aether.bypass');
      expect(rig.failures, isEmpty);
    });

    testWidgets('that the viewer picks holds, until it is automatic again', (
      tester,
    ) async {
      final origin = await Origin.start('pick');
      final rig = await _open(tester, origin.stream(_ladder));
      await rig.playsOn();
      final best = _best(tester);
      await rig.until('it loads the best', () => rig.height == best);

      await rig.engine.selectTrack(rig.ref(TrackType.video, '480p'));
      await rig.until('it loads the pick', () => rig.height == 480);
      await Future<void>.delayed(_second);
      final asked = (await origin.requests()).length;
      await rig.seekAndLand(_second * 400);
      await rig.until('it shows the pick', () => rig.now.videoHeight == 480);
      await rig.playsOn(seconds: 5);
      expect(rig.height, 480);
      expect(await origin.foldersAfter(asked), contains('v480'));
      expect(
        (await origin.foldersAfter(asked)).intersection({'v720', 'v1080'}),
        isEmpty,
      );

      await rig.engine.selectTrack(const TrackRef.auto(TrackType.video));
      await rig.until(
        'it shows the best again',
        () => rig.height == best && rig.now.videoHeight == best,
      );
      expect(rig.since(0).where((it) => it == PlaybackState.opening).length, 1);
    });

    testWidgets('stays at the greatest height, but a pick may be above it', (
      tester,
    ) async {
      final origin = await Origin.start('limit');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        preferences: const TrackPreferences(maxVideoHeight: 720),
      );
      await rig.playsOn(seconds: 5);
      expect(rig.height, 720);
      expect(await origin.foldersAfter(0), isNot(contains('v1080')));
      await rig.seekAndLand(_second * 300);
      await rig.playsOn(seconds: 3);
      expect(await origin.foldersAfter(0), isNot(contains('v1080')));
      expect(rig.now.videoHeight, 720);

      await rig.engine.selectTrack(rig.ref(TrackType.video, '1080p'));
      await rig.until('it shows the pick', () => rig.now.videoHeight == 1080);
      await rig.engine.selectTrack(const TrackRef.auto(TrackType.video));
      await rig.until('the limit holds again', () => rig.height == 720);
    });

    // AVPlayer goes by the size of its view. For a picture of 1700 lines it takes
    // 4K by itself, and for one of 1548 it stays at 1080p. So on a screen that
    // 1080p covers the picture is made larger than the screen here, and it is the
    // engine that says no; elsewhere it is the engine that wants more.
    testWidgets('is 4K only where 1080p does not cover the screen', (
      tester,
    ) async {
      final screen = tester.view.display.size;
      final own = min(screen.shortestSide, screen.longestSide * 9 / 16);
      final isEnough = own * 0.8 <= 1080;
      final lines = isEnough ? 1700 : 1548;
      final best = isEnough ? 1080 : 2160;
      final origin = await Origin.start('uhd');
      final rig = Rig();
      await tester.pumpWidget(_picture(tester, rig, lines));
      await rig.engine.open(
        origin.stream('uhd/master.m3u8'),
        budget: deviceBudget,
      );
      await rig.playsOn(seconds: 8);
      debugPrint(
        'HLS 4K: ${own.round()} lines, a picture of $lines: ${rig.height}, '
        '${await origin.foldersAfter(0)}',
      );
      expect(rig.height, best);
      if (isEnough) {
        expect(await origin.foldersAfter(0), isNot(contains('2160')));
      }

      // The viewer may have what the engine doesn't take by itself.
      final other = isEnough ? 2160 : 1080;
      final watch = Stopwatch()..start();
      await rig.engine.selectTrack(rig.ref(TrackType.video, '${other}p'));
      await rig.until('the pick loads', () => rig.height == other);
      debugPrint('HLS 4K: the pick of $other after ${watch.elapsed}');
      await rig.engine.selectTrack(const TrackRef.auto(TrackType.video));
      await rig.until('the screen counts again', () => rig.height == best);
      expect(rig.failures, isEmpty);
    });

    // In a small window it takes less, and in full screen more again.
    testWidgets('follows the size of the picture', (tester) async {
      final screen = tester.view.display.size;
      final own = min(screen.shortestSide, screen.longestSide * 9 / 16);
      if (own * 0.8 <= 1080) return markTestSkipped('1080p covers this screen');
      final origin = await Origin.start('uhd');
      final rig = Rig();
      await tester.pumpWidget(_picture(tester, rig, 700));
      await rig.engine.open(
        origin.stream('uhd/master.m3u8'),
        budget: deviceBudget,
      );
      await rig.playsOn(seconds: 6);
      expect(rig.height, 1080);
      await tester.pumpWidget(_picture(tester, rig, 1548));
      await rig.until('it is large', () => rig.height == 2160);
      expect(rig.failures, isEmpty);
    });

    testWidgets('is the lowest where all are above the limit', (tester) async {
      final origin = await Origin.start('lowest');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        preferences: const TrackPreferences(maxVideoHeight: 240),
      );
      await rig.playsOn(seconds: 3);
      expect(rig.now.videoHeight, 480);
      expect(
        (await origin.foldersAfter(0)).intersection({'v720', 'v1080'}),
        isEmpty,
      );
    });
  });

  group('the headers', () {
    /// What came to [door] for playlists, segments, keys and all else.
    void expectAll(Door door, Set<String> names, {required String what}) {
      expect(door.knocks, isNotEmpty, reason: what);
      final others = door.knocks.where((it) => !setEquals(it.headers, names));
      expect(others, isEmpty, reason: what);
    }

    final all = Door.headers.keys.toSet();
    final withoutAuthorization = all.difference({'Authorization'});

    RemoteSource through(Door door, String path) => RemoteSource(
      uri: door.uri(path),
      mediaType: MediaType.hls,
      headers: Door.headers,
      isLiveHint: false,
    );

    testWidgets('A05: go with every playlist, segment, key and subtitle', (
      tester,
    ) async {
      final origin = await Origin.start('headers');
      for (final (path, start) in [
        (_ladder, null),
        (_ladder, _second * 60),
        (_aes, null),
        // The engine may put a server of its own before a film that begins in its
        // middle.
        (_aes, _second * 60),
      ]) {
        final door = await Door.open(origin);
        final rig = await _open(
          tester,
          through(door, path),
          start: start,
          preferences: const TrackPreferences(subtitleLanguages: ['en']),
        );
        await rig.playsOn(seconds: 2);
        expectAll(door, all, what: '$path from $start');
        if (path == _aes) {
          final keys = door.knocks.where((it) => it.path.endsWith('key.bin'));
          expect(keys, isNotEmpty, reason: '$path from $start');
        }
        if (start == null) expect(rig.now.route, 'aether.bypass');
        await rig.dispose();
      }
    });

    testWidgets('go to a second host that the playlists name', (tester) async {
      final origin = await Origin.start('second');
      for (final path in [_ladder, _aes]) {
        final first = await Door.open(origin);
        final second = await Door.open(origin);
        first
          ..next = second
          ..namesNext = true;
        final rig = await _open(tester, through(first, path));
        await rig.playsOn(seconds: 2);
        expectAll(first, all, what: '$path, the first');
        expectAll(second, all, what: '$path, the second');
        await rig.dispose();
      }
    });

    testWidgets('go on behind a redirect, but for Authorization', (
      tester,
    ) async {
      final origin = await Origin.start('hop');
      for (final (what, sendsOn) in <(String, bool Function(String))>[
        ('all of it', (_) => true),
        ('the master', (path) => path.endsWith('master.m3u8')),
        ('segments and keys', (path) => !path.endsWith('.m3u8')),
      ]) {
        for (final path in [_ladder, _aes]) {
          final first = await Door.open(origin);
          final second = await Door.open(origin);
          first
            ..next = second
            ..sendsOn = sendsOn;
          final rig = await _open(tester, through(first, path));
          await rig.playsOn(seconds: 2);
          expectAll(first, all, what: '$what of $path, the first');
          if (first.knocks.any((it) => sendsOn(it.path))) {
            expectAll(
              second,
              withoutAuthorization,
              what: '$what of $path, the second',
            );
          }
          await rig.dispose();
        }
      }
    });

    testWidgets('take along the cookie that a playlist has brought', (
      tester,
    ) async {
      final origin = await Origin.start('cookie');
      for (final own in [false, true]) {
        final door = await Door.open(origin)
          ..cookie = 'theirs';
        final rig = await _open(
          tester,
          RemoteSource(
            uri: door.uri(_ladder),
            mediaType: MediaType.hls,
            headers: {if (own) 'Cookie': Door.headers['Cookie']!},
            isLiveHint: false,
          ),
        );
        await rig.playsOn(seconds: 2);
        final segments = door.knocks.where((it) => it.path.contains('/seg'));
        final (came, count) = (
          segments.where((it) => it.cookies.contains('theirs')).length,
          segments.length,
        );
        debugPrint('HLS cookie, own $own: theirs with $came of $count');
        // AVPlayer leaves it out where the source has a `Cookie` of its own.
        expect(came, own ? 0 : count);
        if (own) {
          expect(segments.every((it) => it.cookies.contains('own')), isTrue);
        }
        await rig.dispose();
      }
    });
  });

  group('the sound', () {
    testWidgets('is in the language that the viewer wants, and another one', (
      tester,
    ) async {
      final origin = await Origin.start('sound');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        preferences: const TrackPreferences(audioLanguages: ['ja']),
      );
      await rig.playsOn(seconds: 2);
      expect(rig.tracks(TrackType.audio).map((it) => it.label), [
        'English',
        'Japanese',
      ]);
      expect(rig.selected(TrackType.audio)?.language, 'ja');
      expect(await origin.foldersAfter(0), contains('aud_jpn'));

      final asked = (await origin.requests()).length;
      final place = rig.place;
      await rig.engine.selectTrack(rig.ref(TrackType.audio, 'English'));
      await rig.until(
        'the English one plays',
        () => rig.selected(TrackType.audio)?.label == 'English',
      );
      await rig.playsOn(seconds: 2);
      expect(rig.place, greaterThan(place));
      expect(await origin.foldersAfter(asked), contains('aud_eng'));
    });

    testWidgets('alone is ready without a picture', (tester) async {
      final origin = await Origin.start('radio');
      for (final (path, autoPlay) in [
        (_radio, true),
        (_radio, false),
        // Without its master nobody says that it has no picture.
        ('accept/radio/sound.m3u8', true),
        ('accept/radio/sound.m3u8', false),
      ]) {
        final clock = Stopwatch()..start();
        final rig = await _open(
          tester,
          origin.stream(path),
          autoPlay: autoPlay,
        );
        await rig.until('it is ready', () => rig.isReady);
        debugPrint(
          'HLS radio, master ${path == _radio}, play $autoPlay: ready after '
          '${clock.elapsedMilliseconds} ms',
        );
        if (autoPlay) {
          await rig.playsOn();
        } else {
          await rig.staysPaused(Duration.zero);
        }
        expect(rig.now.route, 'aether.bypass');
        expect(rig.failures, isEmpty);
        await rig.dispose();
      }
    });
  });

  // It plays the sound of such a film and says nothing.
  group('a picture that AVPlayer has no track for', () {
    for (final (what, path) in [
      ('HEVC in a transport stream', 'hevc_ts/master.m3u8'),
      ('HEVC in one, without a master', 'hevc_ts/index.m3u8'),
      ('MPEG-2, without a master', 'mpeg2_ts/index.m3u8'),
    ]) {
      testWidgets('is shown all the same: $what', (tester) async {
        final origin = await Origin.start('unshown');
        final clock = Stopwatch()..start();
        final rig = await _open(tester, origin.stream('formats/$path'));
        await rig.until('it plays', () => rig.plays);
        final after = clock.elapsed;
        expect(rig.now.videoHeight, 720);
        await rig.playsOn(seconds: 5);
        await rig.seekAndLand(_second * 40);
        await rig.playsOn(seconds: 2);
        debugPrint(
          'HLS $what: plays on ${rig.now.route} after '
          '${after.inMilliseconds} ms, told ${rig.failures.toList()}',
        );
        expect(rig.failures.where((it) => !it.recoverable), isEmpty);
        await rig.until(
          'it ends',
          () => rig.now.state == PlaybackState.ended,
          limit: _second * 40,
        );
      });
    }
  });

  group('the subtitles', () {
    /// Lines of [language] shall come and go within 200 ms, [delay] later than in
    /// the file.
    Future<void> expectOnTime(
      Rig rig,
      String language, {
      Duration delay = Duration.zero,
    }) async {
      final late = <int>[];
      String? last;
      final heard = rig.engine.events.listen((event) {
        if (event is! CuesChanged || event.cues.isEmpty) return;
        final number = RegExp('^$language cue (\\d+) at')
            .firstMatch(event.cues.single.text)?[1];
        if (number == null) return late.add(99999);
        // It comes once more when its end is known.
        if (number == last) return;
        last = number;
        final due = _second * (4 * (int.parse(number) - 1)) + delay;
        late.add((rig.place - due).inMilliseconds);
      });
      // The line that shows already came when it was chosen, or the delay.
      await rig.until('$language shows', () => rig.line.startsWith(language));
      await rig.until('it has gone', () => rig.line.isEmpty);
      late.clear();
      await rig.until('three more lines have come', () => late.length >= 3);
      await heard.cancel();
      debugPrint('HLS $language, delay $delay: late by $late ms');
      expect(late, everyElement(inInclusiveRange(-200, 200)));
    }

    testWidgets('are those the viewer wants, on time, and none when off', (
      tester,
    ) async {
      final origin = await Origin.start('text');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        preferences: const TrackPreferences(subtitleLanguages: ['es']),
      );
      await rig.playsOn();
      expect(rig.tracks(TrackType.text).map((it) => it.label), [
        'English',
        'Spanish',
      ]);
      expect(rig.selected(TrackType.text)?.label, 'Spanish');
      await expectOnTime(rig, 'SPA');
      await rig.engine.selectTrack(rig.ref(TrackType.text, 'English'));
      await expectOnTime(rig, 'ENG');

      await rig.seekAndLand(_second * 241);
      await rig.until('the line there shows', () => rig.line.contains('61 at'));
      await rig.engine.pause();
      await rig.engine.seekTo(_second * 101);
      await rig.until('in a pause too', () => rig.line.contains('cue 26 at'));
      await rig.engine.play();

      await rig.engine.selectTrack(const TrackRef.off(TrackType.text));
      await rig.until('nothing shows', () => rig.line.isEmpty);
      expect(rig.selected(TrackType.text), isNull);
      final heard = rig.heard.length;
      await rig.playsOn(seconds: 5);
      expect(rig.heard.skip(heard).whereType<CuesChanged>(), isEmpty);
    });

    testWidgets('are off where nobody wants any', (tester) async {
      final origin = await Origin.start('notext');
      final rig = await _open(tester, origin.stream(_ladder));
      await rig.playsOn(seconds: 5);
      expect(rig.selected(TrackType.text), isNull);
      expect(rig.line, isEmpty);
    });

    // iOS and macOS 27 offer to write down what is spoken where a stream has no
    // text in the viewer's language, and AVPlayer takes it that there are captions
    // where a playlist says nothing of any. Chosen by itself, the first of them
    // kept the device listening for as long as the film played.
    testWidgets('are only those that the playlist names', (tester) async {
      final origin = await Origin.start('own');
      final shelf = await Shelf.open();
      const german =
          'TYPE=SUBTITLES,GROUP-ID="s",NAME="German",LANGUAGE="de",'
          'AUTOSELECT=YES';
      const written =
          'TYPE=SUBTITLES,GROUP-ID="s",NAME="Written by a machine",'
          'LANGUAGE="en",AUTOSELECT=YES,'
          'CHARACTERISTICS="public.machine-generated"';
      const captions =
          'TYPE=CLOSED-CAPTIONS,GROUP-ID="c",NAME="Captions",INSTREAM-ID="CC1"';
      for (final (name, media, says, listed, on) in [
        ('nothing', <String>[], '', <String>[], null),
        ('none', <String>[], ',CLOSED-CAPTIONS=NONE', <String>[], null),
        ('other', [german], ',SUBTITLES="s"', ['German'], null),
        (
          'both',
          [german, captions],
          ',SUBTITLES="s",CLOSED-CAPTIONS="c"',
          ['German', 'Captions'],
          null,
        ),
        (
          'written',
          [german, written],
          ',SUBTITLES="s",CLOSED-CAPTIONS=NONE',
          ['German', 'Written by a machine'],
          'Written by a machine',
        ),
      ]) {
        final film = shelf.put(
          '$name.m3u8',
          text: [
            '#EXTM3U\n#EXT-X-VERSION:4',
            '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",'
                'LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,'
                'URI="${origin.media('hls/aud_eng/index.m3u8')}"',
            for (final one in media)
              one == captions
                  ? '#EXT-X-MEDIA:$one'
                  : '#EXT-X-MEDIA:$one,'
                        'URI="${origin.media('hls/sub_eng/index.m3u8')}"',
            '#EXT-X-STREAM-INF:BANDWIDTH=1700000,RESOLUTION=854x480,'
                'CODECS="avc1.4d401f,mp4a.40.2",AUDIO="a"$says',
            '${origin.media('hls/v480/index.m3u8')}\n',
          ].join('\n'),
        );
        final rig = await _open(
          tester,
          RemoteSource(uri: film, mediaType: MediaType.hls, isLiveHint: false),
          preferences: const TrackPreferences(subtitleLanguages: ['en']),
        );
        await rig.playsOn(seconds: 5);
        final texts = rig.tracks(TrackType.text);
        expect(
          texts.map((it) => it.label),
          unorderedEquals(listed),
          reason: name,
        );
        expect(rig.selected(TrackType.text)?.label, on, reason: name);
        final places = {
          for (final it in texts)
            int.parse(it.ref.id.split(':').last): it.label,
        };
        Future<bool> isRight() async {
          final place = (await _diagnostics.textsInAVPlayer()).on;
          return place == null ? on == null : places[place] == on;
        }

        expect(await isRight(), isTrue, reason: '$name, in AVPlayer');
        final offered = (await _diagnostics.textsInAVPlayer()).offered;
        debugPrint('HLS $name: $offered');
        final own = [
          for (var i = 0; i < offered.length; i++)
            if (!places.containsKey(i)) i,
        ];
        if (name == 'nothing') expect(own, isNotEmpty);
        // The system's settings for captions put one on in the middle of a film.
        for (final place in own) {
          final now = await _diagnostics.textsInAVPlayer(putOn: place);
          expect(now.on, place, reason: '$name: ${offered[place]} is on');
          await waitUntil('$name: ${offered[place]} is off again', isRight);
        }
        if (on != null) {
          await rig.until('a line shows', () => rig.line.startsWith('ENG'));
        }
        await rig.dispose();
      }
    });

    testWidgets('come earlier and later', (tester) async {
      final origin = await Origin.start('delay');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        start: _second * 60,
        preferences: const TrackPreferences(subtitleLanguages: ['en']),
      );
      await rig.playsOn();
      for (final delay in [_second * 2, _second * -2, Duration.zero]) {
        await rig.engine.setDelays(subtitles: delay);
        await Future<void>.delayed(_second);
        await expectOnTime(rig, 'ENG', delay: delay);
      }
    });

    // `round.sh` takes a picture of the simulator's screen when it reads the line:
    // the app here draws no text, so whatever is there AVPlayer has drawn.
    // Chosen once AVPlayer has begun to load, a subtitle was read only from where
    // the picture was loaded to, up to half a minute further on.
    testWidgets('are there with the first picture', (tester) async {
      final origin = await Origin.start('first-line');
      for (final (language, start, line) in [
        ('en', 41, 'ENG cue 11 at'),
        ('es', 201, 'SPA cue 51 at'),
        ('en', 0, 'ENG cue 1 at'),
      ]) {
        // Through a door, for it has an address that nothing knows yet.
        final door = await Door.open(origin);
        final rig = await _open(
          tester,
          RemoteSource(
            uri: door.uri(_ladder),
            mediaType: MediaType.hls,
            isLiveHint: false,
          ),
          start: _second * start,
          preferences: TrackPreferences(subtitleLanguages: [language]),
        );
        await rig.playsOn();
        expect(rig.line, contains(line));
        await rig.dispose();
      }
    });

    // AVPlayer says each line once. The engine names the text as its own a moment
    // after the start, and has no line of it.
    testWidgets('stay when a setting has them read once more', (tester) async {
      final origin = await Origin.start('once-more');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        start: _second * 40,
        preferences: const TrackPreferences(subtitleLanguages: ['en']),
      );
      await rig.until('a line shows', () => rig.line.contains('cue 11 at'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await rig.engine.setSubtitleStyle(
        const SubtitleStyle(assRendering: AssRendering.appStyle),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(rig.place, lessThan(_second * 43), reason: 'its line is due');
      expect(rig.line, contains('cue 11 at'));
    });

    testWidgets('are not drawn by AVPlayer', (tester) async {
      final origin = await Origin.start('drawn');
      final rig = await _open(
        tester,
        origin.stream(_ladder),
        start: _second * 41,
        preferences: const TrackPreferences(subtitleLanguages: ['en']),
      );
      await rig.until('a line shows', () => rig.line.contains('cue 11 at'));
      await rig.engine.pause();
      expect(rig.line, isNotEmpty);
      debugPrint('HLS TAKE A PICTURE');
      await Future<void>.delayed(_second * 6);
      expect(rig.line, isNotEmpty);
    });
  });

  /// Forty seconds that say nothing in a playlist of what is in the picture:
  /// from 0:12 on a line of three seconds every four, "CC1 at 00:12".
  group('captions in the picture', () {
    Future<Rig> open(
      WidgetTester tester,
      String name, {
      TrackPreferences preferences = const TrackPreferences(),
    }) async {
      final origin = await Origin.start('captions');
      final rig = Rig();
      await rig.show(tester);
      await rig.engine.open(
        origin.stream('accept/captions/$name.m3u8'),
        budget: deviceBudget,
        preferences: preferences,
      );
      await rig.playsOn(seconds: 1);
      return rig;
    }

    testWidgets('are a track once they are seen, and nobody chooses it', (
      tester,
    ) async {
      final rig = await open(
        tester,
        'master',
        preferences: const TrackPreferences(subtitleLanguages: ['en']),
      );
      expect(rig.tracks(TrackType.text), isEmpty);
      await rig.until(
        'they are a track',
        () => rig.tracks(TrackType.text).isNotEmpty,
        limit: _second * 20,
      );
      debugPrint(
        'CAPTIONS: a track at ${rig.place}, ${rig.tracks(TrackType.text)}',
      );
      // AVPlayer has a line a second before it shows.
      expect(rig.place, greaterThan(_second * 10));
      expect(rig.place, lessThan(_second * 14));
      final captions = rig.tracks(TrackType.text).single;
      expect(captions.codec, 'eia_608');
      expect(captions.language, isNull);
      expect(captions.selected, isFalse);
      await rig.playsOn(seconds: 5);
      expect(rig.line, isEmpty);
      expect(
        rig.heard.whereType<CuesChanged>().where((it) => it.cues.isNotEmpty),
        isEmpty,
        reason: 'nobody has seen a line',
      );

      await rig.engine.selectTrack(captions.ref);
      await rig.until('a line shows', () => rig.line.contains('CC1 at 00:'));
      expect(rig.selected(TrackType.text)?.ref, captions.ref);
      await rig.seekAndLand(_second * 2);
      await rig.playsOn(seconds: 2);
      // Before the first one it stays a track.
      expect(rig.selected(TrackType.text)?.ref, captions.ref);
      expect(rig.line, isEmpty);
      await rig.engine.selectTrack(const TrackRef.off(TrackType.text));
      await rig.seekAndLand(_second * 24);
      await rig.playsOn(seconds: 3);
      expect(rig.line, isEmpty);
      expect(rig.tracks(TrackType.text), hasLength(1));
      expect(rig.failures, isEmpty);
    });

    for (final (name, what) in [
      ('empty_master', 'with nothing in them'),
      ('none', 'that a playlist says are not there'),
    ]) {
      testWidgets('$what are no track', (tester) async {
        final rig = await open(tester, name);
        await rig.playsOn(seconds: name == 'none' ? 16 : 6);
        expect(rig.tracks(TrackType.text), isEmpty);
      });
    }

    testWidgets('that a playlist names are a track at once', (tester) async {
      final rig = await open(tester, 'named');
      final named = rig.tracks(TrackType.text).single;
      expect((named.label, named.language), ('English', 'en'));
      await rig.engine.selectTrack(named.ref);
      await rig.until(
        'a line shows',
        () => rig.line.contains('CC1 at 00:'),
        limit: _second * 20,
      );
    });
  });

  group('under a wrong type', () {
    wronglyTypedPlaylists();

    testWidgets('a file plays all the same', (tester) async {
      final origin = await Origin.start('files');
      for (final (path, isLive) in [
        // On macOS this may end with a player that no test may show there.
        if (Platform.isIOS) ...[('prog.mkv', false), ('prog.mkv', null)],
        ('prog.mp4', false),
      ]) {
        final rig = await _open(tester, origin.stream(path, isLive: isLive));
        await rig.playsOn();
        debugPrint('HLS $path, hint $isLive: route ${rig.now.route}');
        expect(rig.failures, isEmpty, reason: path);
        await rig.dispose();
      }
    });

    testWidgets('a playlist that grows as fast as it plays is live', (
      tester,
    ) async {
      final origin = await Origin.start('endless');
      for (final (mediaType, name) in [
        (MediaType.hls, null),
        // The engine finds the playlist, and never that it is live.
        (MediaType.progressive, 'film'),
      ]) {
        // The second is there for two minutes already, and nothing of a list
        // that long counts as a file that comes faster than it plays.
        final door = await Door.open(origin)
          ..hasEnd = false
          ..parts = name == null ? 10 : 20;
        final rig = await _open(
          tester,
          RemoteSource(
            uri: door.uri(_ladder, as: name),
            mediaType: mediaType,
          ),
        );
        await rig.playsOn();
        // Until it has kept pace with the time for a minute it may be a film
        // whose playlist lacks the last line.
        await rig.until(
          'it is live',
          () => rig.now.isLive,
          limit: const Duration(seconds: 100),
        );
        expect(rig.now.duration, Duration.zero, reason: '$mediaType');
        expect(rig.failures, isEmpty, reason: '$mediaType');
        await rig.dispose();
      }
    });
  });
}

/// [host]: the server's name, see [Door.host].
void wronglyTypedPlaylists({String host = '127.0.0.1'}) {
  testWidgets('a playlist plays all the same', (tester) async {
    final origin = await Origin.start('types');
    for (final (what, mediaType, name, type) in [
      ('HLS as a file', MediaType.progressive, 'film', null),
      ('HLS as a file, as video/mp4', MediaType.progressive, 'film', 'mp4'),
      ('HLS as video/mp4', MediaType.hls, 'film', 'mp4'),
      ('HLS as video/mp4 with its name', MediaType.hls, 'x.m3u8', 'mp4'),
    ]) {
      final door = await Door.open(origin)
        ..host = host;
      if (type != null) door.playlistType = 'video/$type';
      final clock = Stopwatch()..start();
      final rig = await _open(
        tester,
        RemoteSource(
          uri: door.uri(_ladder, as: name),
          mediaType: mediaType,
          isLiveHint: false,
        ),
      );
      await rig.playsOn();
      final playlists = door.knocks.where((it) => !it.path.contains('/seg'));
      debugPrint(
        'HLS $what: plays after ${clock.elapsedMilliseconds} ms, '
        '${playlists.length} playlists',
      );
      expect(rig.now.route, 'aether.bypass', reason: what);
      expect(rig.tracks(TrackType.video), hasLength(3), reason: what);
      expect(rig.failures, isEmpty, reason: what);
      await rig.dispose();
    }
  });
}
