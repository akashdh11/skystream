@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_mpv.dart';

/// Where `tool/qoe/mkaccept.sh` has put its films.
final _media =
    Platform.environment['SKY_ACCEPT_MEDIA'] ?? '../../tool/qoe/media/accept';

Object get _skip => skipWithoutLibmpv != false
    ? skipWithoutLibmpv
    : File('$_media/flags.mkv').existsSync()
    ? false
    : 'Set SKY_ACCEPT_MEDIA to the folder that tool/qoe/mkaccept.sh fills.';

// The engine's tracks on a real mpv, which shows and plays nothing.
void main() {
  test('sounds and subtitles come and go as they are picked', skip: _skip, () async {
    // A server that wants a header of its own, and gives a Russian subtitle in
    // Windows' encoding without saying so.
    final headers = <HttpHeaders>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      headers.add(request.headers);
      if (request.uri.path == '/ru.srt') {
        request.response.add(
          await File('$_media/subs_cp1251.srt').readAsBytes(),
        );
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    ExternalSubtitle subtitle(String name) => ExternalSubtitle(
      uri: Uri.parse('http://127.0.0.1:${server.port}/$name'),
      label: name,
      language: 'ru',
      headers: const {'X-Own': 'yes'},
      charset: 'windows-1251',
    );

    late MpvClient client;
    final engine = MpvPlayerEngine(
      MpvEngineConfig(
        clientFactory: (options) async =>
            client = await startMpv({...options, 'vo': 'null', 'ao': 'null'}),
      ),
    );
    final changes = <TracksChanged>[];
    engine.events.listen((event) {
      if (event is TracksChanged) changes.add(event);
    });

    TrackRef ref(TrackType type, String id) => TrackRef(type, id);
    List<String> selected() => [
      for (final track in engine.tracks)
        if (track.selected) track.ref.id,
    ];
    Future<void> shows(String property, String words) =>
        waitUntil('$property is "$words"', () async {
          try {
            final text = await client.getProperty(property);
            return words.isEmpty ? text == '' : '$text'.contains(words);
          } on MpvException {
            return words.isEmpty; // Without a subtitle there is none.
          }
        });
    // Ours are the first and the second of mpv's subtitles.
    Future<(Object?, Object?)> playing() async =>
        (await client.getProperty('aid'), await client.getProperty('sid'));
    Future<void> isReady() => waitUntil(
      'it plays',
      () => engine.current.state == PlaybackState.ready,
    );

    await engine.open(
      LocalSource(
        File('$_media/flags.mkv').absolute.uri,
        subtitles: [subtitle('gone.srt'), subtitle('ru.srt')],
      ),
      budget: BufferBudget.test,
      preferences: const TrackPreferences(
        audioLanguages: ['ja'],
        subtitleLanguages: ['en'],
      ),
    );
    await isReady();
    await waitUntil('the tracks are told', () => engine.tracks.isNotEmpty);
    expect(
      [for (final track in engine.tracks) track.ref.id],
      [
        ...['v:1', 'a:1', 'a:2', 'a:3', 's:1', 's:2', 's:3', 'x:1', 'x:2'],
      ],
    );
    // The Japanese sound, and of the English subtitles the full one.
    expect(selected(), ['v:1', 'a:3', 's:2']);
    expect(await playing(), (3, 2));
    expect(changes, hasLength(1));
    expect(headers, isEmpty);

    await engine.selectTrack(ref(TrackType.audio, 'a:2'));
    expect(selected(), ['v:1', 'a:2', 's:2']);
    expect((await playing()).$1, 2);

    // One that nobody has gives the old one back.
    await engine.selectTrack(ref(TrackType.text, 'x:1'));
    expect(selected(), ['v:1', 'a:2', 'x:1']);
    await waitUntil('the old one is back', () => selected().last == 's:2');
    expect((await playing()).$2, 2);

    await engine.selectTrack(ref(TrackType.text, 'x:2'));
    await shows('sub-text', 'Это русская реплика');
    expect(selected(), ['v:1', 'a:2', 'x:2']);
    expect(engine.tracks, hasLength(9));
    expect(headers.last.value('X-Own'), 'yes');
    expect(headers, hasLength(2));
    expect(
      await client.getProperty('file-local-options/access-references'),
      isFalse,
    );

    // In the wrong encoding it is other letters, in the right one ours again.
    await engine.setSubtitleEncoding('iso-8859-1');
    await shows('sub-text', 'Ýòî ðóññêàÿ');
    await engine.setSubtitleEncoding(null);
    await shows('sub-text', 'Это русская реплика');
    expect(selected(), ['v:1', 'a:2', 'x:2']);
    expect(headers, hasLength(2));

    await engine.selectSecondarySubtitle(ref(TrackType.text, 's:2'));
    expect(await client.getProperty('secondary-sid'), 2);
    expect(selected().last, 'x:2');

    // Opened again it is all there, though mpv begins anew.
    changes.clear();
    await engine.playback.reopen(const Duration(seconds: 20));
    await waitUntil(
      'it is there again',
      () => engine.current.clock.now > const Duration(seconds: 19),
    );
    await isReady();
    await shows('sub-text', 'Это русская реплика');
    await waitUntil(
      'the second one is back',
      () async => await client.getProperty('secondary-sid') == 2,
    );
    expect(selected(), ['v:1', 'a:2', 'x:2']);
    expect((await playing()).$1, 2);
    expect(headers, hasLength(2));
    expect(changes, isEmpty);

    // The first one takes the place of the second.
    await engine.selectTrack(ref(TrackType.text, 's:2'));
    expect((await playing()).$2, 2);
    expect(await client.getProperty('secondary-sid'), isFalse);
    await engine.selectTrack(const TrackRef.off(TrackType.text));
    expect(selected(), ['v:1', 'a:2']);
    await shows('sub-text', '');

    expect(await engine.addSubtitle(subtitle('gone.srt')), isFalse);
    // It was there before: it stays the track it was, and off.
    expect(await engine.addSubtitle(subtitle('ru.srt')), isTrue);
    expect(selected(), ['v:1', 'a:2']);
    await engine.selectTrack(ref(TrackType.text, 'x:2'));
    expect(selected(), ['v:1', 'a:2', 'x:2']);
    expect(headers, hasLength(4));
    await shows('sub-text', 'Это русская реплика');

    // A step goes one picture on or back, and never shows that mpv plays for it.
    await engine.pause();
    Future<Duration> standsStill() async {
      late Duration position;
      await waitUntil('it stands where mpv does', () async {
        final time = await client.getProperty('time-pos') as double;
        position = engine.current.clock.now;
        return !engine.current.clock.playing &&
            (position.inMicroseconds / 1e6 - time).abs() < 0.001 &&
            await client.getProperty('pause') == true;
      });
      return position;
    }

    final before = await standsStill();
    final paused = <bool>[];
    engine.snapshots.listen((snapshot) => paused.add(snapshot.paused));
    await engine.frameStep();
    await waitUntil('a step on', () => engine.current.clock.now > before);
    final after = await standsStill();
    expect(after - before, lessThan(const Duration(milliseconds: 100)));
    await engine.frameStep(backward: true);
    await waitUntil('a step back', () => engine.current.clock.now < after);
    expect(await standsStill(), before);
    expect(paused, everyElement(isTrue));

    final stats = await engine.stats();
    expect(stats.videoDecoder, 'h264');
    expect(stats.audioDecoder, 'aac');
    expect(stats.extra['mpv-version'], contains('mpv'));

    // The next film begins without any of that.
    await engine.open(
      LocalSource(File('$_media/ass.mkv').absolute.uri),
      budget: BufferBudget.test,
    );
    await isReady();
    await waitUntil('its tracks are told', () => engine.tracks.isNotEmpty);
    expect(selected(), ['v:1', 'a:1']);
    expect(
      await client.getProperty('file-local-options/access-references'),
      isTrue,
    );
    await engine.dispose();
    final left = Directory.systemTemp.listSync().where(
      (entry) => p.basename(entry.path).startsWith('sky_player_mpv_'),
    );
    expect(left, isEmpty);
  });

  test(
    'a subtitle that grows is the same track, and its line stands',
    skip: _skip,
    () async {
      final folder = await Directory.systemTemp.createTemp('grows');
      addTearDown(() => folder.delete(recursive: true));
      final file = File(p.join(folder.path, 'grows.srt'));
      const line = '1\n00:00:00,000 --> 00:10:00,000\nIt stands\n\n';
      await file.writeAsString(line);

      late MpvClient client;
      final engine = MpvPlayerEngine(
        MpvEngineConfig(
          clientFactory: (options) async =>
              client = await startMpv({...options, 'vo': 'null', 'ao': 'null'}),
        ),
      );
      addTearDown(engine.dispose);
      await engine.open(
        LocalSource(File('$_media/flags.mkv').absolute.uri),
        budget: BufferBudget.test,
        preferences: const TrackPreferences(subtitles: SubtitleSelection.off),
      );
      await waitUntil(
        'it plays',
        () => engine.current.state == PlaybackState.ready,
      );
      Future<String> words() async {
        try {
          return '${await client.getProperty('sub-text')}';
        } on MpvException {
          return '';
        }
      }

      final subtitle = ExternalSubtitle(uri: file.absolute.uri, label: 'Grows');
      expect(await engine.addSubtitle(subtitle), isTrue);
      await waitUntil(
        'its line shows',
        () async => await words() == 'It stands',
      );
      final tracks = engine.tracks;

      // Many lines more, and somebody who never looks away.
      final more = [
        for (var i = 2; i < 3000; i++)
          '$i\n00:20:00,000 --> 00:20:01,000\nLine $i\n\n',
      ].join();
      await file.writeAsString('$line$more');
      final seen = <String>[];
      var isOver = false;
      final looks = () async {
        while (!isOver) {
          seen.add(await words());
        }
      }();
      expect(await engine.addSubtitle(subtitle), isTrue);
      isOver = true;
      await looks;
      expect(seen, isNotEmpty);
      expect(seen.toSet(), {'It stands'});
      expect(engine.tracks, tracks);
      final rows = await client.getProperty('track-list') as List<Object?>;
      expect(
        rows.where((row) => (row! as Map)['external'] == true),
        hasLength(1),
      );
    },
  );

  // The app offers them from the computer's own files and can't read them.
  group('of the .sub files', () {
    late MpvClient client;
    late Directory folder;

    Future<MpvPlayerEngine> plays(String film, {Duration? start}) async {
      folder = await Directory.systemTemp.createTemp('sub_files');
      addTearDown(() => folder.delete(recursive: true));
      final engine = MpvPlayerEngine(
        MpvEngineConfig(
          clientFactory: (options) async =>
              client = await startMpv({...options, 'vo': 'null', 'ao': 'null'}),
        ),
      );
      addTearDown(engine.dispose);
      await engine.open(
        LocalSource(File(film).absolute.uri),
        start: start,
        budget: BufferBudget.test,
        preferences: const TrackPreferences(subtitles: SubtitleSelection.off),
      );
      await waitUntil(
        'it plays',
        () => engine.current.state == PlaybackState.ready,
      );
      return engine;
    }

    Future<Object?> ask(String property) async {
      try {
        return await client.getProperty(property);
      } on MpvException {
        return null; // Without a line there is none.
      }
    }

    test('a MicroDVD shows its lines', skip: _skip, () async {
      final engine = await plays('$_media/flags.mkv');
      final file = File(p.join(folder.path, 'film.sub'));
      // FFmpeg knows one by its first three lines.
      await file.writeAsString(
        '{0}{100000}First|second\n{100010}{100020}Next\n'
        '{100030}{100040}Last\n',
      );
      final subtitle = ExternalSubtitle(uri: file.absolute.uri, label: 'Micro');
      expect(await engine.addSubtitle(subtitle), isTrue);
      await waitUntil(
        'its line shows',
        () async => await ask('sub-text') == 'First\nsecond',
      );
    });

    test(
      'a VobSub has its size and colours from its index',
      skip: _skip,
      () async {
        const samples = 'samples/vobsub';
        if (!File('$_media/$samples.sub').existsSync()) {
          return markTestSkipped('The samples are not there.');
        }
        // Its first line is there from 2:12.5 to 2:17.5.
        final engine = await plays(
          '$_media/../prog.mp4',
          start: const Duration(seconds: 134),
        );
        for (final ending in ['.sub', '.idx']) {
          await File('$_media/$samples$ending')
              .copy(p.join(folder.path, 'film$ending'));
        }
        final file = File(p.join(folder.path, 'film.sub'));
        final subtitle = ExternalSubtitle(uri: file.absolute.uri, label: 'Vob');
        expect(await engine.addSubtitle(subtitle), isTrue);
        await waitUntil('its line shows', () async {
          final start = await ask('sub-start');
          return start is double && (start - 132.499).abs() < 0.01;
        });
        final added = await client.getProperty('current-tracks/sub') as Map;
        expect(p.extension('${added['external-filename']}'), '.idx');
        expect(added['codec'], 'dvd_subtitle');
        expect(engine.tracks.last.label, 'Vob');
      },
    );
  });
}
