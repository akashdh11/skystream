@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_mpv.dart';

final _qoe = p.absolute('../../tool/qoe');

Object get _skip => skipWithoutLibmpv != false
    ? skipWithoutLibmpv
    : File('$_qoe/media/hls/master.m3u8').existsSync()
    ? false
    : 'Run tool/qoe/mkmedia.sh, which makes a stream in three qualities.';

/// As an app's: what refills it shows how fast the line is.
const _budget = BufferBudget(
  maxBytes: 64 << 20,
  diskCacheBytes: 0,
  minBuffer: Duration(seconds: 40),
  maxBuffer: Duration(seconds: 40),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 2),
  backBuffer: Duration(seconds: 10),
);

/// The test server of `tool/qoe`, on a line that can be made slower and faster.
final class _Line {
  _Line._(this._port);

  static Future<_Line> start({required int kbps, String? films}) async {
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    final server = await Process.start('python3', [
      ...['-B', '$_qoe/server.py', '--bind', '127.0.0.1'],
      ...['--rate', '$kbps', films ?? '$_qoe/media', '$port'],
    ]);
    final line = _Line._(port);
    addTearDown(() async {
      // Or the feed it has started would go on.
      await line.ask('live-stop');
      server.kill();
      await server.exitCode;
    });
    await waitUntil('the server answers', () async {
      try {
        return await line.ask('host') != null;
      } on SocketException {
        return false;
      }
    });
    return line;
  }

  final int _port;

  Uri at(String path) => Uri.parse('http://127.0.0.1:$_port/$path');

  Future<Object?> ask(String what) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(at('_control/$what'));
      final response = await request.close();
      return jsonDecode(await utf8.decodeStream(response));
    } finally {
      client.close();
    }
  }

  Future<void> carries(int kbps) => ask('rate?kbps=$kbps');
}

/// An engine on a real mpv, and what it has told.
final class _Player {
  _Player({this.keepsSubtitles = false}) {
    engine.snapshots.listen((now) {
      if (now.state != _state) _log('${now.state.name} at ${now.clock.now}');
      if (now.state == PlaybackState.buffering) _wait.start();
      if (now.state == PlaybackState.ready) _wait.stop();
      _state = now.state;
    });
    engine.events.listen((event) {
      if (event is TracksChanged) _log('plays $height');
      if (event is Failed) _log('$event');
    });
    addTearDown(engine.dispose);
  }

  late final engine = MpvPlayerEngine(
    MpvEngineConfig(
      clientFactory: (options) async {
        client = await startMpv({...options, 'vo': 'null', 'ao': 'null'});
        return keepsSubtitles ? _KeepsSubtitles(client) : client;
      },
    ),
  );
  late MpvClient client;

  /// Whether this mpv leaves the stream's subtitle on, so that it won't read the
  /// stream again for another track.
  final bool keepsSubtitles;
  final _clock = Stopwatch()..start();
  final _wait = Stopwatch();
  PlaybackState? _state;

  /// How long the picture has stood, in seconds.
  double get waited => _wait.elapsedMilliseconds / 1000;

  double get position => engine.current.clock.now.inMilliseconds / 1000;

  /// How tall the quality is that plays.
  int? get height => engine.tracks
      .where((it) => it.ref.type == TrackType.video && it.selected)
      .firstOrNull
      ?.height;

  TrackRef quality(int height) =>
      engine.tracks.firstWhere((it) => it.height == height).ref;

  TrackRef inLanguage(TrackType type, String language) => engine.tracks
      .firstWhere((it) => it.ref.type == type && it.language == language)
      .ref;

  /// Whether a subtitle has a line now. [text] is mpv's name for the first or the
  /// second one's.
  Future<bool> shows(String text) async =>
      '${await client.getProperty(text)}'.isNotEmpty;

  /// Whether mpv has a value for [property] now.
  Future<bool> knows(String property) async {
    try {
      return await client.getProperty(property) != null;
    } on MpvException {
      return false;
    }
  }

  void _log(String what) => debugPrint(
    '${(_clock.elapsedMilliseconds / 1000).toStringAsFixed(1)} s: $what',
  );

  Future<void> open(
    Uri uri, {
    bool isLive = false,
    int? maxHeight,
    Duration? start,
  }) => engine.open(
    RemoteSource(
      uri: uri,
      mediaType: inferMediaType(uri: uri),
      isLiveHint: isLive,
    ),
    budget: _budget,
    start: start,
    preferences: TrackPreferences(maxVideoHeight: maxHeight),
  );

  /// Waits until it plays, and tells what: the tracks may come behind the picture.
  Future<void> plays() => waitUntil(
    'it plays',
    () => engine.current.state == PlaybackState.ready && height != null,
  );
}

/// Doesn't hear that a subtitle is to go.
final class _KeepsSubtitles implements MpvClient {
  _KeepsSubtitles(this._client);

  final MpvClient _client;

  @override
  Future<void> setProperty(String name, Object value) async {
    if (name.endsWith('sid') && value == 'no') return;
    await _client.setProperty(name, value);
  }

  @override
  String get clientName => _client.clientName;
  @override
  Map<String, int> get refusedOptions => _client.refusedOptions;
  @override
  Stream<MpvEvent> get events => _client.events;
  @override
  bool get isAlive => _client.isAlive;
  @override
  Future<Object?> command(List<Object?> command) => _client.command(command);
  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) =>
      _client.commandNamed(name, args);
  @override
  Future<Object?> getProperty(String name) => _client.getProperty(name);
  @override
  void observeProperty(String name) => _client.observeProperty(name);
  @override
  Future<void> destroy() => _client.destroy();
}

/// A minute of a film in two qualities whose pictures lean on later ones, with
/// one key frame in six seconds: that of a part of HLS.
Future<String> _filmOfLeaningPictures() async {
  final folder = await Directory.systemTemp.createTemp('sky_film_');
  addTearDown(() => folder.delete(recursive: true));
  const pictures = 'testsrc2=size=640x360:rate=24:duration=60';
  const sound = 'sine=frequency=330:sample_rate=48000:duration=60';
  final made = await Process.run('ffmpeg', [
    ...['-v', 'error', '-f', 'lavfi', '-i', pictures],
    ...[
      '-f',
      'lavfi',
      '-i',
      sound,
      '-map',
      '0:v',
      '-map',
      '0:v',
      '-map',
      '1:a',
    ],
    ...['-c:v', 'libx264', '-preset', 'veryfast', '-bf', '3', '-g', '144'],
    ...['-keyint_min', '144', '-sc_threshold', '0', '-c:a', 'aac'],
    ...['-b:v:0', '1500k', '-minrate:v:0', '1500k', '-maxrate:v:0', '1500k'],
    ...['-bufsize:v:0', '1500k', '-x264-params:v:0', 'nal-hrd=cbr'],
    ...['-b:v:1', '250k', '-filter:v:1', 'scale=320:180'],
    ...['-f', 'hls', '-hls_time', '6', '-hls_playlist_type', 'vod'],
    ...['-master_pl_name', 'master.m3u8'],
    ...['-var_stream_map', 'v:0,agroup:a v:1,agroup:a a:0,agroup:a'],
    ...['-hls_segment_filename', 'q%v_%03d.ts', 'q%v.m3u8'],
  ], workingDirectory: folder.path);
  expect(made.stderr, isEmpty);
  return folder.path;
}

const _long = Timeout(Duration(minutes: 3));

Future<void> _wait(num seconds) =>
    Future.delayed(Duration(milliseconds: (seconds * 1000).round()));

// The automatic quality on a real mpv, which shows and plays nothing.
void main() {
  setUp(() => LineSpeed.shared = LineSpeed());

  test(
    'the quality follows the line, and a pick stays',
    skip: _skip,
    timeout: _long,
    () async {
      final line = await _Line.start(kbps: 12000);
      final player = _Player();
      await player.open(line.at('hls/master.m3u8'));
      await player.plays();
      expect(player.height, 720);

      await _wait(4);
      await line.carries(1200);
      await waitUntil('it sinks', () => player.height == 480, seconds: 60);
      player._log('stood for ${player.waited} s');

      await line.carries(60000);
      await _wait(6);
      await player.engine.selectTrack(const TrackRef.auto(TrackType.video));
      await waitUntil('it rises', () => player.height == 1080);
      await player.plays();

      await player.engine.selectTrack(player.quality(480));
      await waitUntil('the pick plays', () => player.height == 480);
      await player.plays();
      final before = player.position;
      await _wait(8);
      expect(player.height, 480);
      expect(player.position, greaterThan(before + 6));
      expect(player.engine.current.state, PlaybackState.ready);
    },
  );

  test(
    'another quality leaves the film at its place, before its picture and '
    'in the middle',
    skip: _skip,
    timeout: _long,
    () async {
      LineSpeed.shared = LineSpeed()..recall(20000000);
      final films = await _filmOfLeaningPictures();
      final line = await _Line.start(kbps: 900, films: films);
      final player = _Player();
      await player.open(
        line.at('master.m3u8'),
        start: const Duration(seconds: 27),
      );
      await player.plays();
      final began = player.position;
      expect(player.height, 180, reason: 'the line is too slow for the other');
      expect(began, inInclusiveRange(26.9, 28));

      await line.carries(0);
      await _wait(2);
      final before = player.position;
      final passed = Stopwatch()..start();
      await player.engine.selectTrack(player.quality(360));
      await waitUntil('the pick plays', () => player.height == 360);
      await player.plays();
      await _wait(2);
      expect(
        player.position - before,
        lessThan(passed.elapsedMilliseconds / 1000 + 0.5),
        reason: 'nothing is left out',
      );
    },
  );

  for (final keeps in [false, true]) {
    test(
      "with the stream's own subtitle on, another quality and another sound "
      "come at once${keeps ? ", though mpv won't read it again for them" : ''}",
      skip: _skip,
      timeout: _long,
      () async {
        LineSpeed.shared = LineSpeed()..recall(20000000);
        final line = await _Line.start(kbps: 0);
        final player = _Player(keepsSubtitles: keeps);
        await player.open(line.at('hls/master.m3u8'), maxHeight: 480);
        await player.plays();
        // Its lines overlap where the parts of the stream meet.
        await player.engine.selectTrack(
          player.inLanguage(TrackType.text, 'es'),
        );
        await player.engine.selectSecondarySubtitle(
          player.inLanguage(TrackType.text, 'en'),
        );
        await _wait(8);
        expect(
          player.engine.current.buffered.inSeconds - player.position,
          greaterThan(30),
          reason: 'the change has to come long before the buffer ends',
        );

        await player.engine.selectTrack(player.quality(720));
        // mpv tells the first only of a picture that moves, the other only of a
        // sound that is heard.
        await waitUntil(
          'the picture moves',
          () => player.knows('estimated-vf-fps'),
          seconds: 5,
        );
        await player.engine.selectTrack(
          player.inLanguage(TrackType.audio, 'ja'),
        );
        await waitUntil(
          'the sound is heard',
          () => player.knows('audio-pts'),
          seconds: 5,
        );
        expect(player.height, 720);
        final apart = await player.client.getProperty('avsync');
        expect(
          apart,
          isA<double>().having((it) => it.abs(), 'seconds', lessThan(1)),
        );
        for (final text in ['sub-text', 'secondary-sub-text']) {
          await waitUntil(
            '$text is back',
            () => player.shows(text),
            seconds: 8,
          );
        }
      },
    );
  }

  test(
    'another subtitle or sound of a file is there soon, on a line not much '
    'faster than the film',
    skip: _skip,
    timeout: _long,
    () async {
      // The film has 8 Mbit/s and a key frame every ten seconds, where mpv begins
      // to read again: each pick comes soon behind one.
      final line = await _Line.start(kbps: 12000);
      final player = _Player();
      await player.open(
        line.at('prog.mkv'),
        start: const Duration(seconds: 21),
      );
      await player.plays();

      Future<double> pickAt(num place, TrackType type, String language) async {
        await waitUntil('it is at $place', () => player.position >= place);
        final before = player.waited;
        await player.engine.selectTrack(player.inLanguage(type, language));
        await _wait(0.5);
        await player.plays();
        final stood = player.waited - before;
        player._log('$language stood for ${stood.toStringAsFixed(2)} s');
        return stood;
      }

      // Each line of the subtitles stays for three of four seconds.
      final spanish = await pickAt(22, TrackType.text, 'spa');
      expect(await player.client.getProperty('sub-text'), 'SPA cue 6 at 00:20');
      final english = await pickAt(33, TrackType.text, 'eng');
      expect(await player.client.getProperty('sub-text'), 'ENG cue 9 at 00:32');
      final japanese = await pickAt(43, TrackType.audio, 'jpn');
      expect(
        [spanish, english, japanese],
        everyElement(lessThan(5)),
        reason: 'ten seconds further back it was nine',
      );
    },
  );

  test(
    'a live DASH stream that starts too tall goes on in the right '
    'quality',
    skip: _skip,
    timeout: _long,
    () async {
      final line = await _Line.start(kbps: 0);
      await line.ask('live?kind=dash-ladder&secs=100');
      final manifest = File('$_qoe/media/live/manifest.mpd');
      await waitUntil('the feed has begun', manifest.existsSync);
      await _wait(14);
      final player = _Player();
      await player.open(
        line.at('live/manifest.mpd'),
        isLive: true,
        maxHeight: 480,
      );
      await player.plays();
      expect(player.height, 480);
      final before = player.position;
      await _wait(30);
      expect(player.engine.current.state, PlaybackState.ready);
      expect(player.height, 480);
      // mpv shows this feed's first ten seconds slowly, whatever is asked of it,
      // until the sound has caught up.
      expect(player.position, greaterThan(before + 20));
    },
  );
}
