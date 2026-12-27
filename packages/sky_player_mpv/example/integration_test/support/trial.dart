// The app is plain Flutter, but these tests ask its mpv as well.
// ignore_for_file: implementation_imports
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart' show MpvWithLog;
import 'package:sky_player_mpv_example/test_server.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Makes a player that hands each mpv it starts to [onMpv].
typedef NewPlayer = PlayerEngine Function(void Function(MpvClient mpv) onMpv);

/// The player the app has on this machine, with its window and its sound.
PlayerEngine newAppPlayer(void Function(MpvClient mpv) onMpv) {
  SkyPlayerMpv.config = const MpvEngineConfig();
  MpvWithLog.keep(onStart: onMpv);
  return SkyPlayerPlatform.create();
}

/// A player on trial. It keeps what the player and its mpv tell, so that a check
/// that fails can say what came before.
final class Trial {
  Trial(this.newPlayer) {
    player = newPlayer((mpv) {
      this.mpv = mpv;
      mpv.events.listen((event) {
        if (event is! MpvLogMessage) return;
        _note('[${event.prefix}] ${withoutAddresses(event.text.trim())}');
      });
    });
    player.snapshots.listen((now) {
      final last = _last;
      _last = now;
      states.add(now.state);
      if (now.state != last?.state) _note(now.state.name);
      if (now.state == PlaybackState.buffering) {
        _standsSince ??= _clock.elapsed;
      } else if (_standsSince case final since?) {
        _stoodFor += _clock.elapsed - since;
        _standsSince = null;
      }
      if (last != null) _lookForLeap(last.clock, now.clock);
      if (now.state == PlaybackState.ready) _arrive(now.clock.anchor);
    });
    player.events.listen((event) {
      _note('$event');
      events.add(event);
    });
  }

  final NewPlayer newPlayer;
  late final PlayerEngine player;

  /// The one that runs now. There is none before the first film opens.
  late MpvClient mpv;

  /// The state of every snapshot, and every event, since [forget].
  final List<PlaybackState> states = [];
  final List<PlayerEvent> events = [];

  /// How many seconds the position leapt when nobody sought: ahead, or back.
  final List<double> leaps = [];

  /// How many seconds it has stood and loaded, since [forget].
  double get stoodFor => _stoodFor.inMicroseconds / 1e6;
  Duration _stoodFor = Duration.zero;
  Duration? _standsSince;

  final _clock = Stopwatch()..start();
  final List<String> _notes = [];
  PlayerSnapshot? _last;

  /// Where the film was sent, until it has shown its picture there.
  Duration? _target;
  Future<void>? _ended;

  PlayerSnapshot get now => player.current;
  double get position => now.clock.now.inMicroseconds / 1e6;
  Iterable<Failed> get failures => events.whereType<Failed>();

  void forget() {
    states.clear();
    events.clear();
    leaps.clear();
    _stoodFor = Duration.zero;
  }

  /// Opens [path] of the test server, or an address of its own. [isLive] is what
  /// the app knows of it, as with a title of the kind "live".
  Future<void> open(
    String path, {
    int? start,
    bool? isLive,
    bool autoPlay = true,
    BufferBudget budget = longBudget,
    Map<String, String> headers = const {},
    Map<String, String> clearKeys = const {},
    TrackPreferences preferences = const TrackPreferences(),
  }) {
    final uri = testServer.resolve(path);
    _target = Duration(seconds: start ?? 0);
    return player.open(
      RemoteSource(
        uri: uri,
        mediaType: inferMediaType(uri: uri),
        isLiveHint: isLive,
        headers: headers,
        clearKeys: clearKeys,
        drm: clearKeys.isEmpty ? DrmScheme.none : DrmScheme.clearKey,
      ),
      start: start == null ? null : Duration(seconds: start),
      autoPlay: autoPlay,
      budget: budget,
      preferences: preferences,
    );
  }

  /// Has the test server send a channel of this [kind] until the trial is over,
  /// and answers its path. It is on the air for sixteen seconds by then: at its
  /// very beginning nobody could stay behind its edge.
  ///
  /// There is one channel for all servers that have the same folder of films.
  Future<String> channel(String kind) async {
    final film = testFilms.firstWhere((it) => it.channel == kind);
    final folder = film.path.substring(0, film.path.lastIndexOf('/'));
    _hasChannel = true;
    await startChannel(film);
    final fourth = switch (kind) {
      _ when kind.startsWith('dash') => 'chunk-stream0-00004.m4s',
      'hls-ladder' => '1080/seg00003.ts',
      _ => 'seg00003.ts',
    };
    final since = Stopwatch()..start();
    while (!await _isThere('/$folder/$fourth')) {
      if (since.elapsed.inSeconds > 40) fail('The channel does not go on.');
      await waitFor(500);
    }
    return film.path;
  }

  bool _hasChannel = false;

  Future<void> seek(int second) =>
      player.seekTo(_target = Duration(seconds: second));

  /// Seeks, and answers how many seconds it took until the film was there, with
  /// the time the order waited for its turn.
  Future<double> lands(int second, {int atMost = 30}) async {
    final since = _clock.elapsedMicroseconds;
    await seek(second);
    await until(
      'it lands at second $second',
      () => now.state == PlaybackState.ready,
      atMost: atMost,
    );
    final took = (_clock.elapsedMicroseconds - since) / 1e6;
    expect(now.clock.anchor.inMicroseconds / 1e6, closeTo(second, 1));
    // Until then the player shows the target, so mpv has to say it too.
    expect(await ask('time-pos'), closeTo(second, 1));
    return took;
  }

  /// The first track of [type] that [isIt].
  TrackInfo track(TrackType type, bool Function(TrackInfo it) isIt) =>
      player.tracks.firstWhere((it) => it.ref.type == type && isIt(it));

  /// The value of [property] in mpv, or null while it has none.
  Future<Object?> ask(String property) async {
    try {
      return await mpv.getProperty(property);
    } on MpvException {
      return null;
    }
  }

  /// Waits until [holds], and answers how many seconds that took.
  Future<double> until(
    String what,
    bool Function() holds, {
    int atMost = 30,
  }) async {
    final since = _clock.elapsedMicroseconds;
    double passed() => (_clock.elapsedMicroseconds - since) / 1e6;
    while (!holds()) {
      if (passed() > atMost) fail('Still not after $atMost s: $what');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return passed();
  }

  /// Waits until the film shows its picture at [second], or not far behind.
  Future<double> untilAt(int second, {int atMost = 30}) => until(
    'it shows second $second',
    () =>
        now.state == PlaybackState.ready &&
        position > second - 1 &&
        position < second + 5,
    atMost: atMost,
  );

  /// Waits until the film has played on for some [seconds], and hasn't leapt over
  /// them.
  Future<void> playsOn([int seconds = 1]) async {
    final before = position;
    final leapt = leaps.length;
    await until(
      'it plays on for $seconds s',
      () => position > before + seconds,
      atMost: seconds + 30,
    );
    expect(position, lessThan(before + seconds + 4));
    expect(leaps.skip(leapt).where((it) => it > 1), isEmpty);
  }

  /// Waits until a second of sound has gone out, and answers its codec.
  Future<String> sounds() async {
    final before = await ask('audio-pts') as double? ?? position;
    final clock = Stopwatch()..start();
    while ((await ask('audio-pts') as double? ?? 0) < before + 1) {
      if (clock.elapsed.inSeconds > 20) fail('There is no sound.');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return '${await ask('current-tracks/audio/codec')}';
  }

  /// Plays until [second] and pauses there.
  Future<void> pausesAt(double second) async {
    await player.play();
    await until('it is at $second', () => position >= second, atMost: 60);
    await player.pause();
    await until('it pauses', () => now.paused && !now.clock.playing);
    // The picture that shows is the last one that was asked for.
    await waitFor(100);
  }

  /// Waits until picture and sound belong together, and answers how many seconds
  /// they are apart. A processor that has much to catch up on can be late for a
  /// moment.
  ///
  /// The position goes by the sound, and what mpv says of the two is as old as
  /// its last picture. So this looks whether there are new ones.
  Future<double> isInStep() async {
    var before = await Shot.of(this, 'video');
    await playsOn();
    var after = await Shot.of(this, 'video');
    if (after.height != before.height) {
      // One of the quality before, and the first of the new one.
      before = after;
      await playsOn();
      after = await Shot.of(this, 'video');
    }
    expect(after.from(before), isNotNull, reason: 'The picture stands still.');
    for (var i = 0; ; i++) {
      final apart = (await ask('avsync') as double).abs();
      if (apart < 0.2) return apart;
      if (i == 50) fail('Picture and sound are $apart s apart.');
      await waitFor(100);
    }
  }

  /// What was asked of the test server since this trial began.
  Future<List<Asked>> asked() async {
    final all = await askTestServer('/_control/requests?since=$_since');
    return [
      for (final it in jsonDecode(all) as List<Object?>) Asked(it! as Map),
    ];
  }

  int _since = 0;

  /// Ends the player. Afterwards nothing more comes from it.
  Future<void> end() => _ended ??= player.dispose();

  void _arrive(Duration where) {
    if (_target case final target?
        when (where - target).abs() < const Duration(seconds: 1)) {
      _target = null;
    }
  }

  void _lookForLeap(PlaybackClock last, PlaybackClock now) {
    final expected = last.positionAt(now.anchorMicros);
    final leap = (now.anchor - expected).inMicroseconds / 1e6;
    if (leap.abs() < 0.5 || now.anchor == _target) return;
    _note('a leap of ${leap.toStringAsFixed(2)} s from ${_seconds(expected)}');
    leaps.add(leap);
  }

  static String _seconds(Duration time) =>
      (time.inMicroseconds / 1e6).toStringAsFixed(2);

  void _note(String what) => _notes.add(
    '${_seconds(_clock.elapsed)} s, at ${position.toStringAsFixed(2)}: $what',
  );

  @override
  String toString() =>
      '${now.state.name} at ${position.toStringAsFixed(2)}\n'
      '${_notes.skip(max(0, _notes.length - 40)).join('\n')}';
}

/// A picture as mpv has it on the screen, or would have without one.
final class Shot {
  Shot._(this.width, this.height, this._stride, this._data);

  /// Asks for it as mpv's `screenshot-raw` names it: `video` is the picture
  /// alone, `subtitles` is with them, `window` is all that the window shows.
  static Future<Shot> of(Trial it, String what) async {
    final raw = await it.mpv.command(['screenshot-raw', what, 'bgr0']) as Map;
    return Shot._(
      raw['w'] as int,
      raw['h'] as int,
      raw['stride'] as int,
      raw['data'] as Uint8List,
    );
  }

  final int width;
  final int height;
  final int _stride;
  final Uint8List _data;

  Rgb _at(int x, int y) {
    final i = y * _stride + 4 * x;
    return (r: _data[i + 2], g: _data[i + 1], b: _data[i]);
  }

  /// The colour around a place, given in fractions of the width and the height.
  Rgb around(double x, double y) => _mean([
    for (var dy = -4; dy <= 4; dy++)
      for (var dx = -4; dx <= 4; dx++)
        _at((x * width).round() + dx, (y * height).round() + dy),
  ]);

  /// Where this one differs from [other], and how: null if nowhere. A decoder's
  /// rounding is no difference.
  Difference? from(Shot other) {
    expect((width, height), (other.width, other.height));
    var (left, top, right, bottom) = (width, height, 0, 0);
    final here = <Rgb>[];
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final colour = _at(x, y);
        if (colour.to(other._at(x, y)) <= 24) continue;
        here.add(colour);
        left = min(left, x);
        right = max(right, x);
        top = min(top, y);
        bottom = max(bottom, y);
      }
    }
    if (here.isEmpty) return null;
    return (
      share: here.length / (width * height),
      x: (left + right) / 2 / width,
      y: (top + bottom) / 2 / height,
      colours: here,
    );
  }

  static Rgb _mean(List<Rgb> all) {
    int mean(int Function(Rgb it) part) =>
        all.map(part).reduce((a, b) => a + b) ~/ all.length;
    return (
      r: mean((it) => it.r),
      g: mean((it) => it.g),
      b: mean((it) => it.b),
    );
  }
}

/// The share of the picture that differs, the middle of that, and its colours.
typedef Difference = ({double share, double x, double y, List<Rgb> colours});

typedef Rgb = ({int r, int g, int b});

extension RgbDistance on Rgb {
  /// How far it is from [other] in the part that differs most.
  int to(Rgb other) => [
    (r - other.r).abs(),
    (g - other.g).abs(),
    (b - other.b).abs(),
  ].reduce(max);
}

/// A request the test server has had.
extension type Asked(Map<Object?, Object?> _it) {
  String get path => _it['path']! as String;
  int? get status => _it['status'] as int?;

  /// Why it was refused, if it was.
  String? get why => _it['why'] as String?;
}

/// One thing that is tried with a player. It throws when that isn't as it should
/// be, and answers the numbers worth keeping.
final class Check {
  const Check(this.name, this.run, {this.minutes = 1, this.needsScreen});

  final String name;
  final Future<Map<String, num>> Function(Trial it) run;

  /// How long it may take at most.
  final int minutes;

  /// Why it can only be tried where mpv has a window, if that is so.
  final String? needsScreen;
}

/// Runs each of [checks] with a [newPlayer] of its own, and puts the test server
/// back before and after. Each leaves one line that begins with `NP04`.
void testAll(
  String group,
  List<Check> checks,
  NewPlayer newPlayer, {
  bool hasScreen = true,
}) {
  for (final Check(:name, :run, :minutes, :needsScreen) in checks) {
    // The one who runs it collects these lines.
    // ignore: avoid_print
    void tell(String how) => print('NP04 $group: $name: $how');

    test(
      '$group: $name',
      timeout: Timeout(Duration(minutes: minutes, seconds: 30)),
      () async {
        if (needsScreen != null && !hasScreen) {
          tell('skipped: $needsScreen');
          return markTestSkipped(needsScreen);
        }
        final answer = jsonDecode(await askTestServer('/_control/reset'));
        final it = Trial(newPlayer).._since = (answer as Map)['epochMs'] as int;
        try {
          final numbers = await run(it).timeout(
            Duration(minutes: minutes),
            onTimeout: () => fail('It takes longer than $minutes min.'),
          );
          tell(
            [
              'ok',
              for (final MapEntry(:key, :value) in numbers.entries)
                '$key=${value is double ? value.toStringAsFixed(2) : value}',
            ].join(' '),
          );
        } on Object {
          tell('FAILED');
          final asked = await it.asked();
          // ignore: avoid_print
          print(
            [
              it,
              'The last requests:',
              for (final it in asked.skip(max(0, asked.length - 12)))
                '${it.status} ${it.path} ${it.why ?? ''}',
            ].join('\n'),
          );
          rethrow;
        } finally {
          await it.end();
          await askTestServer('/_control/reset');
          if (it._hasChannel) await askTestServer('/_control/live-stop');
        }
      },
    );
  }
}

Future<bool> _isThere(String path) async {
  final client = HttpClient();
  try {
    final request = await client.headUrl(testServer.resolve(path));
    return (await request.close()).statusCode == HttpStatus.ok;
  } finally {
    client.close(force: true);
  }
}

bool isAnEnd(PlayerEvent event) => event is Failed || event is Ended;

Future<void> waitFor(int milliseconds) =>
    Future.delayed(Duration(milliseconds: milliseconds));

/// Has the test server behave as some hosts do.
Future<void> setHost(Map<String, String> settings) =>
    askTestServer('${Uri(path: '/_control/host', queryParameters: settings)}');

/// A small server on this machine, beside the test server. It ends with the test.
Future<String> serve(
  Future<void> Function(HttpRequest request, HttpResponse response) answer,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    try {
      await answer(request, request.response);
      await request.response.close();
    } on Exception {
      // The player has gone.
    }
  });
  return 'http://127.0.0.1:${server.port}';
}

/// The middle and the longest of [seconds].
Map<String, num> spread(List<double> seconds) {
  final sorted = [...seconds]..sort();
  return {'middle': sorted[sorted.length ~/ 2], 'longest': sorted.last};
}

/// A line to the test server that can go wrong in more ways than the server
/// itself. It ends with the test.
final class Line {
  Line._();

  ServerSocket? _entrance;
  int _port = 0;
  final List<Socket> _ends = [];
  int _cuts = 0;

  String get address => 'http://127.0.0.1:$_port';

  static Future<Line> lay() async {
    final line = Line._();
    await line.comeBack();
    addTearDown(line.goAway);
    return line;
  }

  /// All connections die without a word, as they do when a computer changes from
  /// Wi-Fi to a cable. New ones work.
  void cut() => _cuts++;

  /// All connections end. New ones work.
  void hangUp() {
    for (final end in _ends) {
      end.destroy();
    }
    _ends.clear();
  }

  /// Nobody is there any more, until [comeBack].
  Future<void> goAway() async {
    await _entrance?.close();
    hangUp();
  }

  Future<void> comeBack() async {
    final entrance = _entrance = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      _port,
    );
    _port = entrance.port;
    entrance.listen((near) => unawaited(_join(near)));
  }

  Future<void> _join(Socket near) async {
    final cuts = _cuts;
    final far = await Socket.connect(testServer.host, testServer.port);
    _ends.addAll([near, far]);
    Future<void> hand(Socket from, Socket to) async {
      try {
        await to.addStream(from.where((_) => cuts == _cuts));
      } on SocketException {
        // One end has gone.
      }
      if (cuts == _cuts) to.destroy();
    }

    hand(near, far).ignore();
    hand(far, near).ignore();
  }
}

/// What a computer gives a film.
const longBudget = BufferBudget(
  maxBytes: 128 << 20,
  minBuffer: Duration(seconds: 30),
  maxBuffer: Duration(seconds: 60),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 2),
  backBuffer: Duration(seconds: 30),
  diskCacheBytes: 0,
);

/// What the plan gives a film whose server goes away.
final tenSeconds = longBudget.copyWith(
  minBuffer: const Duration(seconds: 10),
  maxBuffer: const Duration(seconds: 10),
);

/// So little that a server that goes away is soon missed.
const shortBudget = BufferBudget(
  maxBytes: 64 << 20,
  minBuffer: Duration(seconds: 5),
  maxBuffer: Duration(seconds: 5),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 1),
  backBuffer: Duration(seconds: 30),
  diskCacheBytes: 0,
);
