import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../ffi/real_mpv.dart';

/// For a test that plays a film in real time.
const inRealTime = Timeout(Duration(minutes: 3));

/// Our library alone waits for a server. ffmpeg makes the films.
final Object skipWithoutFilms = skipWithoutLibmpv != false
    ? skipWithoutLibmpv
    : _ffmpeg == null
    ? 'Needs ffmpeg to make its films.'
    : false;

final String? _ffmpeg = () {
  try {
    final path = Process.runSync('which', ['ffmpeg']).stdout as String;
    return path.trim().isEmpty ? null : path.trim();
  } on ProcessException {
    return null;
  }
}();

/// An evening with [films], and a server that has them.
Future<Evening> evening(
  Directory films, {
  Duration delay = Duration.zero,
  bool Function(String path)? refuses,
  int status = 403,
  bool isOnBoth = false,
}) async {
  final server = FilmServer(films.path, isOnBoth: isOnBoth)
    ..delay = delay
    ..refuses = refuses ?? ((_) => false)
    ..status = status;
  await server.comeBack();
  addTearDown(server.goAway);
  final evening = Evening(server);
  addTearDown(evening.end);
  return evening;
}

/// Runs ffmpeg in [folder].
Future<void> makeWithFfmpeg(String folder, List<String> arguments) async {
  final made = await Process.run(_ffmpeg!, [
    ...['-nostdin', '-hide_banner', '-loglevel', 'error', '-y'],
    ...arguments,
  ], workingDirectory: folder);
  if (made.exitCode != 0) fail('${made.stderr}');
}

/// The large film of [makeFilms] as DASH with one file for each track, as MP4
/// and as WebM: `tracks/mp4.mpd` and `tracks/webm.mpd`. In `tracks/two.mpd` the
/// MP4 has a second quality, `tracks/again.mp4` ([FilmServer.names]).
Future<void> makeTracks(String folder) async {
  await Directory(p.join(folder, 'tracks')).create();
  const film = ['-i', 'film.mp4', '-c', 'copy'];
  const fragments = '+empty_moov+default_base_moof+global_sidx';
  await Future.wait([
    makeWithFfmpeg(folder, [
      ...[...film, '-map', '0:v', '-movflags', '+frag_keyframe$fragments'],
      'tracks/video.mp4',
    ]),
    makeWithFfmpeg(folder, [
      ...[...film, '-map', '0:a', '-frag_duration', '2000000'],
      ...['-movflags', fragments, 'tracks/audio.mp4'],
    ]),
    makeWithFfmpeg(folder, [
      ...['-i', 'film.mp4', '-map', '0:v', '-c:v', 'libvpx', '-b:v', '9M'],
      ...['-minrate', '9M', '-maxrate', '9M', '-deadline', 'realtime'],
      ...['-cpu-used', '8', '-threads', '4', '-g', '50', 'tracks/video.webm'],
    ]),
    makeWithFfmpeg(folder, [
      ...['-i', 'film.mp4', '-map', '0:a', '-c:a', 'libopus', '-b:a', '96k'],
      'tracks/audio.webm',
    ]),
  ]);
  for (final (name, type, video, audio) in [
    ('mp4', 'mp4', 'avc1.42c015', 'mp4a.40.2'),
    ('webm', 'webm', 'vp8', 'opus'),
    ('two', 'mp4', 'avc1.42c015', 'mp4a.40.2'),
  ]) {
    String quality(String file, String codecs, int bandwidth) =>
        '<Representation id="$file" bandwidth="$bandwidth" codecs="$codecs">'
        '<BaseURL>$file.$type</BaseURL><SegmentBase indexRange="0-1000"/>'
        '</Representation>';
    String track(String kind, String codecs) =>
        '<AdaptationSet mimeType="$kind/$type" contentType="$kind">'
        '${quality(kind, codecs, 9000000)}'
        '${name == 'two' && kind == 'video' ? quality('again', codecs, 4000000) : ''}'
        '</AdaptationSet>';
    File(p.join(folder, 'tracks', '$name.mpd')).writeAsStringSync(
      '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" '
      'type="static" mediaPresentationDuration="PT120S" minBufferTime="PT2S" '
      'profiles="urn:mpeg:dash:profile:isoff-on-demand:2011"><Period>'
      '${track('video', video)}${track('audio', audio)}</Period></MPD>',
    );
  }
}

/// Two minutes with sound: in one file so large that no buffer below the player
/// holds much of it, in parts of two seconds as HLS and as DASH, and as TS. As
/// HLS also with the sound apart, on a clock that begins an hour later, and with
/// pictures that others need before the first one.
Future<void> makeFilms(String folder) async {
  Future<void> make(List<String> arguments) =>
      makeWithFfmpeg(folder, arguments);

  List<String> input(String size, [String more = '']) => [
    ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25$more'],
    ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
    ...['-t', '120', '-c:v', 'libx264', '-preset', 'ultrafast'],
    ...['-pix_fmt', 'yuv420p', '-g', '50', '-keyint_min', '50'],
    ...['-sc_threshold', '0', '-c:a', 'aac', '-ac', '2'],
  ];

  await Directory(p.join(folder, 'hls')).create();
  await Directory(p.join(folder, 'dash')).create();
  for (final name in ['picture', 'sound', 'later', 'mp4']) {
    await Directory(p.join(folder, name)).create();
  }
  await Future.wait([
    make([
      ...input('480x270', ',noise=alls=60:allf=t'),
      ...['-b:v', '9M', '-maxrate', '9M', '-bufsize', '9M'],
      ...['-movflags', '+faststart', 'film.mp4'],
    ]),
    make([
      ...input('160x90'),
      ...['-f', 'hls', '-hls_time', '2', '-hls_playlist_type', 'vod'],
      ...['-hls_segment_filename', 'hls/%d.ts', 'hls/film.m3u8'],
    ]),
    make([
      ...input('160x90'),
      ...['-f', 'dash', '-seg_duration', '2', '-use_template', '1'],
      ...[
        '-use_timeline',
        '0',
        '-init_seg_name',
        r'init$RepresentationID$.mp4',
      ],
      ...['-media_seg_name', r'$RepresentationID$-$Number$.m4s'],
      'dash/film.mpd',
    ]),
    make([...input('160x90'), '-f', 'mpegts', 'channel.ts']),
    make([
      ...[...input('160x90'), '-preset', 'veryfast', '-bf', '3', '-f', 'hls'],
      ...['-hls_time', '2', '-hls_playlist_type', 'vod'],
      ...['-hls_segment_type', 'fmp4', '-hls_fmp4_init_filename', 'init.mp4'],
      ...['-hls_segment_filename', 'mp4/%d.m4s', 'mp4/film.m3u8'],
    ]),
    for (final (name, more) in [
      ('picture', ['-an']),
      ('sound', ['-vn']),
      ('later', ['-output_ts_offset', '3600']),
    ])
      make([
        ...input('160x90'),
        ...more,
        ...['-f', 'hls', '-hls_time', '2', '-hls_playlist_type', 'vod'],
        ...['-hls_segment_filename', '$name/%d.ts', '$name/film.m3u8'],
      ]),
  ]);
}

/// A playlist of [makeFilms]' film with the sound apart, which is at [address].
String Function() soundApart(String address) =>
    () =>
        '#EXTM3U\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="b",DEFAULT=YES,'
        'AUTOSELECT=YES,URI="${address}sound/film.m3u8"\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=500000,AUDIO="a",'
        'CODECS="avc1.42c00b,mp4a.40.2"\npicture/film.m3u8\n';

/// Which part of a film [path] is, from zero on. -1 for anything else.
int numberOf(String path) => switch (p.posix.extension(path)) {
  '.ts' => int.parse(p.posix.basenameWithoutExtension(path)),
  '.m4s' => int.parse(path.split('-').last.split('.').first) - 1,
  _ => -1,
};

/// A film, the engine that plays it, and what it tells.
final class Evening {
  Evening(this.server) {
    engine.snapshots.listen((now) {
      final last = states.lastOrNull;
      states.add(now.state);
      if (now.state != PlaybackState.buffering) {
        if (last == PlaybackState.buffering) {
          stoodFor = _stoodSince;
          longestStand = max(longestStand, stoodFor);
        }
      } else if (last != PlaybackState.buffering) {
        _since = clock.elapsed;
      }
    });
    engine.events.listen((event) {
      if (event is Failed) told.add(event);
      if (event is SoundMissing) missedSound++;
      if (event is Failed || event is Ended) _note('$event');
    });
  }

  final FilmServer server;
  final clock = Stopwatch()..start();
  late MpvClient client;
  late final engine = MpvPlayerEngine(
    MpvEngineConfig(
      clientFactory: (options) async {
        client = await startMpv({...options, 'vo': 'null', 'ao': 'null'});
        client.events.listen((event) {
          if (event is! MpvLogMessage) return;
          _note('[${event.prefix}] ${event.text}');
          if (event.text.contains('skipping')) leftOut.add(event.text);
          if (event.text.contains('Invalid video')) leaps.add(event.text);
          if (event.text.contains('Gave up on the server')) timesGivenUp++;
          if (event.text.contains('Gave up on a single')) partsGivenUp++;
        });
        return client;
      },
    ),
  );

  final List<Failed> told = [];

  /// How often it said that there is no more of the sound.
  int missedSound = 0;
  final List<PlaybackState> states = [];
  final List<String> leftOut = [];
  final List<String> leaps = [];

  /// How often mpv has stopped waiting for the server.
  int timesGivenUp = 0;

  /// And for how many parts it has, while the server had others.
  int partsGivenUp = 0;
  final List<String> _log = [];

  /// How long the film stood before it failed or went on, in seconds.
  double stoodFor = 0;

  /// The longest of these, over the whole film.
  double longestStand = 0;
  Duration _since = Duration.zero;
  double get _stoodSince => (clock.elapsed - _since).inMilliseconds / 1000;

  /// How long it stands by now, or stood last.
  double get stoodNow =>
      engine.current.state == PlaybackState.buffering ? _stoodSince : stoodFor;

  /// Whether the film has ended, in one way or the other.
  bool get isOver => switch (engine.current.state) {
    PlaybackState.ended || PlaybackState.failed => true,
    _ => false,
  };

  double get position => engine.current.clock.now.inMilliseconds / 1000;

  /// Whether the film has stood since it showed its first picture.
  bool get hasStood => states
      .skip(states.indexOf(PlaybackState.ready))
      .contains(PlaybackState.buffering);

  void _note(String what) => _log.add(
    '${(clock.elapsed.inMilliseconds / 1000).toStringAsFixed(2)} '
    'at ${position.toStringAsFixed(2)}: ${withoutAddresses(what)}',
  );

  /// Everything it has told, and mpv.
  String get log => _log.join('\n');

  @override
  String toString() =>
      '${engine.current.state}, stood $stoodFor\n'
      '${_log.skip(max(0, _log.length - 40)).join('\n')}';

  Future<void>? _ended;
  Future<void> end() => _ended ??= engine.dispose();

  Future<void> open(
    String path, {
    Duration? start,
    bool? isLive,
    MediaType? type,
    Map<String, String> headers = const {},
    TrackPreferences preferences = const TrackPreferences(),
    BufferBudget budget = _small,
    bool keepPicture = false,
  }) => engine.open(
    RemoteSource(
      uri: server.address.resolve(path),
      mediaType: type ?? inferMediaType(uri: server.address.resolve(path)),
      isLiveHint: isLive,
      headers: headers,
    ),
    start: start,
    preferences: preferences,
    budget: budget,
    keepPicture: keepPicture,
  );

  /// How wide the picture is that mpv shows. Null when it shows none.
  Future<int?> get widthShown async =>
      await client.getProperty('vo-configured') == true
      ? await client.getProperty('video-out-params/w') as int?
      : null;

  static const _small = BufferBudget(
    maxBytes: 64 << 20,
    minBuffer: Duration(seconds: 5),
    maxBuffer: Duration(seconds: 5),
    startBuffer: Duration(seconds: 1),
    afterRebuffer: Duration(seconds: 1),
    backBuffer: Duration(seconds: 30),
    diskCacheBytes: 0,
  );

  Future<void> until(
    String what,
    bool Function() condition, {
    int atMost = 60,
  }) async {
    final since = clock.elapsed;
    while (!condition()) {
      if ((clock.elapsed - since).inSeconds >= atMost) {
        fail('Still not after $atMost s: $what\n$this');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  /// How far picture and sound are apart, in seconds.
  Future<double> offSync() async =>
      (await client.getProperty('avsync') as num?)?.toDouble().abs() ?? 0;
}

/// The app hears that the server refuses the film, which goes on by itself if it
/// can.
final isRefusedForNow = isA<Failed>()
    .having((it) => it.kind, 'kind', FailureKind.expired)
    .having((it) => it.httpStatus, 'status', 403)
    .having((it) => it.recoverable, 'recoverable', isTrue);

/// Forty-five seconds of the film ahead.
const farAhead = BufferBudget(
  maxBytes: 96 << 20,
  minBuffer: Duration(seconds: 45),
  maxBuffer: Duration(seconds: 45),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 1),
  backBuffer: Duration(seconds: 5),
  diskCacheBytes: 0,
);

/// A server that can go and come back, and refuse what it likes.
final class FilmServer {
  FilmServer(this.folder, {this.isOnBoth = false});

  final String folder;

  /// Whether it is there over IPv6 as well, under a name for both.
  final bool isOnBoth;

  /// Over which of the two it takes requests and never answers them, and over
  /// which it refuses all.
  InternetAddressType? silentOver;
  InternetAddressType? refusesOver;
  Duration delay = Duration.zero;
  bool Function(String path) refuses = ((_) => false);
  int status = HttpStatus.forbidden;

  /// What it says in place of [status] for single files.
  int? Function(String path) statusOf = ((_) => null);

  /// When it has refused something, by a clock of its own.
  final List<Duration> refusedAt = [];
  Duration get now => _clock.elapsed;

  /// For how many seconds it wants to be left alone when it refuses.
  int? retryAfter;

  /// How much of a file it sends before it hangs up, and whether it says how long
  /// the file is. It knows no ranges then.
  double? sends;
  bool tellsLength = true;

  /// Files in place of which it sends a page to sign in, as if that were they.
  bool Function(String path) sendsPage = ((_) => false);

  /// Whether it sets a cookie with a playlist or a manifest, and refuses the
  /// parts of the film to whoever doesn't bring it back.
  bool wantsItsCookie = false;

  /// Whether it sets a cookie with each answer, and sends whoever doesn't bring
  /// it to the same address again.
  bool sendsBackForItsCookie = false;

  /// Files of which the second half never comes: it hangs up.
  bool Function(String path) cuts = ((_) => false);

  /// Requests that it takes and never answers.
  bool Function(String path) forgets = ((_) => false);

  /// How many bytes of a file it sends before it falls silent. It doesn't hang up.
  int? Function(String path) silentAfter = ((_) => null);

  /// Has a request for itself, if it answers true.
  Future<bool> Function(HttpRequest request)? takes;

  /// How many bytes one answer has at most. It ends at a multiple of them, so
  /// that what comes doesn't depend on where a player begins to read.
  int? most;

  /// How many bits the line carries in a second, for all answers together.
  int? rate;
  Duration _isFree = Duration.zero;

  /// From now on nothing more comes of the answers that are under way with this
  /// [rate]. It doesn't hang up, and those to later requests come.
  void hush() => _hushed++;
  int _hushed = 0;

  final Stopwatch _clock = Stopwatch()..start();

  /// Files that it also has under another name.
  final Map<String, String> names = {'/tracks/again.mp4': '/tracks/video.mp4'};

  /// Whether it sends a file only as a whole, whatever part it is asked for.
  bool sendsWhole = false;

  /// Whether it sends all of a file that it is asked for from the start, and says
  /// nothing of the parts that it sends as well.
  bool hidesParts = false;

  /// Whether it answers each range as if it knew them, and sends the bytes of the
  /// file's beginning.
  bool makesUpRanges = false;

  /// Playlists it writes itself, by their path.
  final Map<String, String Function()> writes = {};
  final List<String> asked = [];

  /// What came with each request for a file, as `name: value`.
  final List<String> heard = [];

  /// How many connections it has, those included on which nothing is asked.
  int get connections => _servers.fold(
    0,
    (count, server) => count + server.connectionsInfo().total,
  );

  final List<HttpServer> _servers = [];
  int _port = 0;
  Uri get address =>
      Uri.parse('http://${isOnBoth ? 'localhost' : '127.0.0.1'}:$_port');

  Future<void> goAway() async {
    final servers = [..._servers];
    _servers.clear();
    await Future.wait([
      for (final server in servers) server.close(force: true),
    ]);
  }

  Future<void> comeBack() async {
    for (final at in [
      InternetAddress.loopbackIPv4,
      if (isOnBoth) InternetAddress.loopbackIPv6,
    ]) {
      final server = await HttpServer.bind(
        at,
        _port,
        v6Only: at.type == InternetAddressType.IPv6,
      );
      _servers.add(server);
      _port = server.port;
      server.listen(
        (request) => unawaited(_answer(request, at.type).catchError((_) {})),
      );
    }
  }

  Future<void> _answer(HttpRequest request, InternetAddressType over) async {
    final HttpRequest(:response, uri: Uri(:path)) = request;
    asked.add(path);
    request.headers.forEach(
      (name, values) => heard.addAll(values.map((value) => '$name: $value')),
    );
    if (over == silentOver || forgets(path)) return;
    if (await takes?.call(request) ?? false) return;
    if (over == refusesOver) {
      refusedAt.add(now);
      response.statusCode = status;
      return response.close();
    }
    await Future<void>.delayed(delay);
    if (path == '/channel') {
      if (!refuses(path)) return _broadcast(response);
      refusedAt.add(now);
      response.statusCode = status;
      return response.close();
    }
    if (wantsItsCookie) {
      if (const {'.m3u8', '.mpd', '.php'}.contains(p.posix.extension(path))) {
        response.cookies.add(Cookie('seen', '1')..path = '/');
      } else if (!request.cookies.any((cookie) => cookie.name == 'seen')) {
        response.statusCode = status;
        return response.close();
      }
    }
    if (sendsBackForItsCookie &&
        !request.cookies.any((cookie) => cookie.name == 'seen')) {
      response.cookies.add(Cookie('seen', '1')..path = '/');
      return response.redirect(request.uri);
    }
    if (writes[path] case final write?) {
      response.headers.contentType = switch (p.posix.extension(path)) {
        '.mpd' => ContentType('application', 'dash+xml'),
        // As a script does whose author thought no more of it.
        '.php' => ContentType.html,
        _ => ContentType('application', 'x-mpegurl'),
      };
      response.write(write());
      return response.close();
    }
    if (sendsPage(path)) {
      response.headers.contentType = ContentType.html;
      response.write('<!DOCTYPE html><p>Please sign in to go on.</p>');
      return response.close();
    }
    final file = File(p.join(folder, (names[path] ?? path).substring(1)));
    final isRefused = refuses(path);
    if (isRefused || !file.existsSync()) {
      if (isRefused) refusedAt.add(now);
      if (retryAfter case final after? when isRefused) {
        response.headers.set(HttpHeaders.retryAfterHeader, after);
      }
      response.statusCode = isRefused
          ? statusOf(path) ?? status
          : HttpStatus.notFound;
      return response.close();
    }
    final length = file.lengthSync();
    if (sends case final part?) {
      final sent = (length * part).round();
      return _breakOff(
        response,
        tellsLength
            ? '200 OK\r\nContent-Length: $length\r\n\r\n'
            // One piece, and no last one.
            : '200 OK\r\nTransfer-Encoding: chunked\r\n\r\n'
                  '${sent.toRadixString(16)}\r\n',
        file.openRead(0, sent),
      );
    }
    final all = request.headers.value(HttpHeaders.rangeHeader) == 'bytes=0-';
    final range = sendsWhole || hidesParts && all
        ? null
        : RegExp(r'^bytes=(\d+)-(\d*)$')
              .firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
    final from = int.parse(range?[1] ?? '0');
    var last = int.tryParse(range?[2] ?? '') ?? length - 1;
    if (most case final most? when range != null) {
      last = min(last, from - from % most + most - 1);
    }
    final half = cuts(path) ? max(from, length ~/ 2) : null;
    final silentAt = from + (silentAfter(path) ?? length);
    if (half != null || silentAt <= last) {
      final part = 'Content-Range: bytes $from-$last/$length';
      return _breakOff(
        response,
        '${range == null ? '200 OK' : '206 Partial Content\r\n$part'}\r\n'
        'Content-Length: ${last + 1 - from}\r\n\r\n',
        file.openRead(from, half ?? silentAt),
        hangsUp: half != null,
      );
    }
    if (!sendsWhole && !hidesParts) {
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    }
    if (range != null) {
      response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $from-$last/$length',
        );
    }
    response.contentLength = last + 1 - from;
    final behind = makesUpRanges ? from : 0;
    final what = file.openRead(from - behind, last + 1 - behind);
    if (rate == null) {
      await response.addStream(what);
      return response.close();
    }
    response.bufferOutput = false;
    final hushed = _hushed;
    await for (final some in what) {
      for (var at = 0; at < some.length; at += 8192) {
        final piece = some.sublist(at, min(some.length, at + 8192));
        await _carry(piece.length);
        if (hushed != _hushed) return;
        response.add(piece);
        await response.flush();
      }
    }
    await response.close();
  }

  /// Waits until the line has carried so many bytes more.
  Future<void> _carry(int bytes) async {
    final now = _clock.elapsed;
    if (_isFree < now) _isFree = now;
    if (rate case final rate?) {
      _isFree += Duration(microseconds: bytes * 8 * 1000000 ~/ rate);
    }
    await Future<void>.delayed(_isFree - now);
  }

  /// Sends the [head] of an answer and [what] there is of the rest, and hangs up
  /// or says nothing more.
  Future<void> _breakOff(
    HttpResponse response,
    String head,
    Stream<List<int>> what, {
    bool hangsUp = true,
  }) async {
    final socket = await response.detachSocket(writeHeaders: false);
    socket.write('HTTP/1.1 $head');
    await socket.addStream(what);
    await socket.flush();
    if (hangsUp) await socket.close();
  }

  /// Eight seconds of the channel, a little faster than it plays. Then the
  /// server hangs up.
  Future<void> _broadcast(HttpResponse response) async {
    final film = File(p.join(folder, 'channel.ts')).readAsBytesSync();
    final second = film.length ~/ 120;
    response
      ..headers.contentType = ContentType('video', 'mp2t')
      ..bufferOutput = false;
    // The first part at once: a player that comes gets what others have seen.
    var sent = 0;
    for (var i = 0; i < 16; i++) {
      final end = min(film.length, sent + (i == 0 ? 4 * second : second ~/ 2));
      response.add(film.sublist(sent, end));
      await response.flush();
      sent = end;
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    await response.close();
  }
}
