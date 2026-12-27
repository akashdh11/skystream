import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';
import 'support/upright.dart';

const _second = Duration(seconds: 1);

/// What a film needs of the link, `prog.mp4` as well as the best of the
/// playlist.
const _kbps = 4460;

/// On a busy Mac an emulator takes ten seconds for a picture.
const _long = Timeout(Duration(minutes: 12));

/// Longer than that the main thread may stand for nothing.
const _mostGap = Duration(milliseconds: 250);

const _inSoftware =
    'This device decodes the film in software, and then there are none.';

/// So many pictures are made before anybody asks.
const _row = 12;

/// The pictures on the seek bar, beside the film that plays.
void main() {
  useDevice();
  setUpAll(_readsTheLog);
  setUp(() => openSeekPreviews(true));
  tearDown(() => openSeekPreviews(false));

  for (final (name, path, type, atOnce) in [
    // The film's own answer stays open while its buffer is full.
    ('a file', 'prog.mp4', MediaType.progressive, 2),
    ('a playlist', 'hls/master.m3u8', MediaType.hls, 1),
  ]) {
    testWidgets('$name shows what is there', (tester) async {
      if (await isTv()) return markTestSkipped('A TV has no such pictures.');
      final since = await resetOrigin();
      final uri = mediaUri('previews', path);
      final player = await Harness.start(tester);
      final engine = player.engine;
      await player.open(
        RemoteSource(uri: uri, mediaType: type),
        autoPlay: false,
        budget: _budget,
      );
      await player.until('ready', (it) => it.state == PlaybackState.ready);
      if (!await _isInHardware(engine)) return markTestSkipped(_inSoftware);
      // What the seek at the end of a drag costs without pictures.
      final gapsAlone = _Gaps();
      await _seek(player, _second * 400);
      await _seek(player, Duration.zero);
      final gapAlone = gapsAlone.end();
      // The film stands and has all that it wants: what is asked from here on
      // is asked for the pictures.
      await _isFull(player);
      final ofTheFilm = (await requestsSince(since)).length;
      final alone = await memory();
      final threadsAlone = await threads();
      final playersAlone = threadsAlone.where(_isPlayers).length;
      expect(await engine.seekPreview(_second * 90, maxWidth: 480), isNull);

      // One more at a time, and the origin refuses it. That would be the end of
      // the pictures.
      // The pictures of a file break its answers off, and an emulator passes the
      // end of a connection on up to 2 s late.
      await tellOrigin('host', {
        'maxconns': '$atOnce',
        'lingers': '0',
        if (type == MediaType.progressive) 'waits': '3000',
      });
      final gaps = _Gaps();
      final before = _took.length;
      await engine.configure(const EngineOptions(seekPreviews: true));
      await _areMade(before + _row);
      if (type == MediaType.progressive) {
        // The answer of the last one ends with it, though its player stays 5 s
        // for the next. So the host has room for another beside the film, or
        // will have within the 3 s that it waits.
        expect(await _playerThreads(), greaterThan(playersAlone));
        expect(await _oneMore(uri), HttpStatus.partialContent);
      }

      // As a finger does: the next one is asked for when an answer is there.
      var answers = 0;
      final waits = <Duration>[];
      for (var at = 30; at < 580; at += 22) {
        final passed = Stopwatch()..start();
        if (await engine.seekPreview(_second * at, maxWidth: 480) != null) {
          answers++;
        }
        waits.add(passed.elapsed);
      }
      waits.sort();
      // Within a second, and what a busy emulator adds to that.
      expect(waits.last, lessThan(_second * 2));
      // Where both have a keyframe at the very place.
      final places = [for (var at = 90; at < 600; at += 150) _second * at];
      final pictures = <Uint8List>[];
      Future<bool> areGone() async => await _playerThreads() <= playersAlone;
      for (final place in places) {
        pictures.add(await _pictureAt(engine, place, areGone));
      }
      final gapDragging = gaps.lap();
      final busy = await memory();
      final threadsBusy = await threads();
      final took = [..._took.skip(before)]..sort();

      final small = await engine.seekPreview(places.first, maxWidth: 100);
      expect((await _decode(small!)).width, 100);
      final whole = await _decode(pictures.first);
      expect((whole.width, whole.height), (320, 180));

      final asked = (await requestsSince(since)).skip(ofTheFilm);
      expect([for (final it in asked) ?it.why], isEmpty);
      final folders = {
        for (final it in asked)
          it.path.split('/').reversed.elementAtOrNull(1) ?? '',
      };
      if (type == MediaType.hls) expect(folders.difference({'hls'}), {'v480'});

      // Nobody asks any more: the decoder goes, and the connection.
      await waitUntil(
        areGone,
        orSay: () => 'the player of the pictures stays',
        limit: _second * 90,
      );
      final after = await memory();

      // A drag ends in a seek of the film, and the pictures have to let go of
      // all they have at once, on the main thread. A file asks for its new place
      // while the host still allows two. A playlist loads its sound beside the
      // picture, so it needs more than it may have here.
      if (type == MediaType.hls) await tellOrigin('reset');
      Future<void> beginOne(Duration place) async {
        // A fast device has all that lies near there by now, and begins none.
        // Switched off and on again, it has nothing.
        await engine.configure(const EngineOptions());
        await engine.configure(const EngineOptions(seekPreviews: true));
        unawaited(engine.seekPreview(place, maxWidth: 480));
        await waitUntil(
          () async => !await areGone(),
          orSay: () => 'no picture is begun',
        );
      }

      gaps.lap();
      for (final place in [_second * 400, _second * 290]) {
        await beginOne(place + _second * 10);
        await _seek(player, place);
        await waitUntil(
          areGone,
          orSay: () => 'the player of the pictures stays after a seek',
          limit: _second * 120,
        );
      }
      final gapAtSeek = gaps.end();
      await _isFull(player);
      expect([for (final it in await requestsSince(since)) ?it.why], isEmpty);

      // While one is being made.
      await beginOne(_second * 200);
      final stop = Stopwatch()..start();
      await engine.stop();
      final stopped = stop.elapsed;
      await nothingRuns();
      final end = (await requestsSince(since)).length;
      await Future<void>.delayed(_second * 3);
      expect((await requestsSince(since)).length, end);
      expect(await engine.seekPreview(places.first, maxWidth: 480), isNull);

      debugPrint(
        'TIMING $name: ${took.length} pictures after ${took.first} to '
        '${took.last} ms, half of them within ${took[took.length ~/ 2]} ms; '
        '$answers of ${waits.length} places of a drag had one, the last after '
        '${waits.last.inMilliseconds} ms; the main thread stood for '
        '${gapDragging.inMilliseconds} ms at most during the drag, '
        '${gapAtSeek.inMilliseconds} ms at the seek after it, '
        '${gapAlone.inMilliseconds} ms at that seek without pictures; a stop '
        'took ${stopped.inMilliseconds} ms; pss ${_mb(alone.pss)} alone, '
        '${_mb(busy.pss)} with pictures, ${_mb(after.pss)} after them; '
        '${asked.length} requests in $folders; threads '
        '${threadsBusy.toSet().difference(threadsAlone.toSet())}',
      );
      expect(answers, waits.length);
      expect(player.said.whereType<Failed>(), isEmpty);
      await _areOf(mediaUri('judge', 'prog.mp4'), places, pictures);
      // An emulator's main thread stands at such a seek without pictures, too.
      expect(gapDragging, lessThan(_mostGap + gapAlone));
      expect(gapAtSeek, lessThan(_mostGap + gapAlone));
    }, timeout: _long);

    testWidgets('$name misses nothing for its pictures on a narrow link', (
      tester,
    ) async {
      if (await isTv()) return markTestSkipped('A TV has no such pictures.');
      await resetOrigin();
      final player = await Harness.start(tester);
      final engine = player.engine;
      await player.open(
        RemoteSource(uri: mediaUri('beside', path), mediaType: type),
        budget: _budget,
      );
      await player.until('playing', (it) => it.clock.playing);
      if (!await _isInHardware(engine)) return markTestSkipped(_inSoftware);

      var alone = await _onNarrowLink(player, (_) async {});
      await engine.configure(const EngineOptions(seekPreviews: true));
      var answers = 0;
      final beside = await _onNarrowLink(player, (i) async {
        final place = _second * (20 + i * 37 % 560);
        if (await engine.seekPreview(place, maxWidth: 320) != null) answers++;
      });
      if (beside.budget < alone.budget) {
        // The device was short of memory in between, so the film has less ahead
        // now, with pictures or without.
        await engine.configure(const EngineOptions());
        alone = await _onNarrowLink(player, (_) async {});
      }
      debugPrint(
        'TIMING $name on a narrow link, a minute alone: $alone; a minute with '
        'pictures: $beside, $answers answers',
      );
      expect(player.said.whereType<Failed>(), isEmpty);
      // Or it would only show that nothing costs nothing. But a film that stands
      // with enough ahead has no more pictures: the device has too much to do.
      if (!beside.stops.any((ahead) => ahead >= _second * 3)) {
        expect(beside.pictures, greaterThan(0));
        expect(answers, greaterThan(0));
      }
      expect(beside.stops.length, lessThanOrEqualTo(alone.stops.length));
      // No two minutes are quite the same: one in a hundred more.
      expect(
        beside.dropped,
        lessThanOrEqualTo(alone.dropped + beside.shown ~/ 100),
      );
    }, timeout: _long);
  }

  // All that it begins with comes from the disk, up to where it had been loaded
  // the time before. When it has played on a while its host is asked, in the
  // middle of a load, and only then is it known that the host sends parts.
  testWidgets('a film that somebody goes on with has them, too', (
    tester,
  ) async {
    if (await isTv()) return markTestSkipped('A TV has no such pictures.');
    await SkyPlayerAndroid.clearDiskCache();
    final uri = mediaUri('again', 'prog.mp4');
    final player = await Harness.start(tester);
    final engine = player.engine;
    final before = _took.length;
    final beginnings = <int>[];
    var playersAlone = 0;
    for (final isAgain in [false, true]) {
      final since = await resetOrigin();
      await player.open(
        RemoteSource(uri: uri, mediaType: MediaType.progressive),
        start: _second * 290,
        autoPlay: isAgain,
        budget: _budget.copyWith(diskCacheBytes: 256 << 20),
      );
      await player.until('ready', (it) => it.state == PlaybackState.ready);
      if (!await _isInHardware(engine)) return markTestSkipped(_inSoftware);
      if (isAgain) {
        await engine.configure(const EngineOptions(seekPreviews: true));
      }
      // On its way there it reads the head of the file, and often a little of
      // what follows before it is stopped. That may ask the host, too.
      final place = isAgain ? beginnings.first : 0;
      Future<List<int>> asked() async => [
        for (final it in await requestsSince(since))
          int.parse(RegExp(r'^bytes=(\d+)-').firstMatch(it.range)?[1] ?? '0'),
      ].where((it) => it >= place).toList();
      await waitUntil(
        () async => (await asked()).isNotEmpty,
        orSay: () => 'the host is asked for nothing',
        limit: _second * 90,
      );
      // It stands from here on. A busy emulator that comes to a stop by itself
      // would end the pictures.
      await engine.pause();
      await _isFull(player);
      // The pictures ask, too, but after the film.
      final from = await asked();
      beginnings.add(isAgain ? from.first : from.reduce(max));
      if (!isAgain) playersAlone = await _playerThreads();
    }
    // The first time the host was asked for the place itself, and the second
    // only for what comes well after that: the disk had the rest.
    expect(beginnings.last, greaterThan(beginnings.first + (4 << 20)));
    await _areMade(before + _row);
    final places = [_second * 90, _second * 540];
    final pictures = [
      for (final place in places)
        await _pictureAt(
          engine,
          place,
          () async => await _playerThreads() <= playersAlone,
        ),
    ];
    await _areOf(uri, places, pictures);
    final at = engine.current.clock.now;
    await engine.play();
    await player.until('3 s on', (it) => it.clock.now >= at + _second * 3);
    expect(player.said.whereType<Failed>(), isEmpty);
  }, timeout: _long);

  testWidgets('a film that was recorded upright has upright pictures', (
    tester,
  ) async {
    if (await isTv()) return markTestSkipped('A TV has no such pictures.');
    await resetOrigin();
    // What lies on 127.0.0.1 is a torrent to the engine, and has none.
    final own = (await NetworkInterface.list(type: InternetAddressType.IPv4))
        .expand((it) => it.addresses)
        .first;
    final uri = await serveUpright(at: own);
    final player = await Harness.start(tester);
    final engine = player.engine;
    await player.open(
      RemoteSource(uri: uri, mediaType: MediaType.progressive),
      autoPlay: false,
      budget: _budget,
    );
    await _isFull(player);
    if (!await _isInHardware(engine)) return markTestSkipped(_inSoftware);
    final playersAlone = await _playerThreads();
    await engine.configure(const EngineOptions(seekPreviews: true));
    final places = [_second * 90, _second * 300, _second * 570];
    final pictures = [
      for (final place in places)
        await _pictureAt(
          engine,
          place,
          () async => await _playerThreads() <= playersAlone,
        ),
    ];
    final whole = await _decode(pictures.first);
    expect(whole.width, 320);
    expect(whole.height, closeTo(568, 1));
    await _areOf(uri, places, pictures);
    expect(player.said.whereType<Failed>(), isEmpty);
  }, timeout: _long);

  testWidgets('a film of 10 bits has none, and misses nothing', (tester) async {
    if (await isTv()) return markTestSkipped('A TV has no such pictures.');
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    final engine = player.engine;
    await player.open(
      RemoteSource(
        uri: mediaUri('ten', 'accept/hi10p.mkv'),
        mediaType: MediaType.progressive,
      ),
      budget: _budget,
    );
    final now = await player.until('playing', (it) => it.clock.playing);
    // Or it had none for its length.
    expect(now.duration, greaterThanOrEqualTo(_second * 60));
    await _isInHardware(engine);
    // One more connection, and the origin would refuse it.
    await tellOrigin('host', {'maxconns': '1'});
    final before = _took.length;
    await engine.configure(const EngineOptions(seekPreviews: true));
    final at = engine.current.clock.now;
    await waitUntil(
      () async {
        expect(await engine.seekPreview(_second * 30, maxWidth: 320), isNull);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        return engine.current.clock.now >= at + _second * 30;
      },
      orSay: () => 'the film stands at ${engine.current.clock.now}',
      limit: _second * 120,
    );
    expect(_took.length, before);
    expect([for (final it in await requestsSince(since)) ?it.why], isEmpty);
    expect(player.said.whereType<Failed>(), isEmpty);
  }, timeout: _long);

  // The reason why a refusal is the end of the pictures: such a host has room
  // for them, but would refuse the film each time that a drag ends.
  testWidgets('a host that is slow to notice who has hung up keeps no film '
      'waiting', (tester) async {
    if (await isTv()) return markTestSkipped('A TV has no such pictures.');
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    final engine = player.engine;
    await player.open(
      RemoteSource(
        uri: mediaUri('slow', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      autoPlay: false,
      budget: _budget,
    );
    await player.until('ready', (it) => it.state == PlaybackState.ready);
    if (!await _isInHardware(engine)) return markTestSkipped(_inSoftware);
    await _isFull(player);
    await tellOrigin('host', {'maxconns': '2', 'lingers': '2000'});
    await engine.configure(const EngineOptions(seekPreviews: true));
    Future<List<String>> refused() async => [
      for (final it in await requestsSince(since)) ?it.why,
    ];
    await waitUntil(
      () async => (await refused()).isNotEmpty,
      orSay: () => 'it refuses nothing',
      limit: _second * 60,
    );
    final made = _took.length;
    for (final place in [_second * 400, _second * 100, _second * 290]) {
      await engine.seekPreview(place + _second * 10, maxWidth: 320);
      // The film's own last connection counts for so long, too.
      await Future<void>.delayed(_second * 3);
      await _seek(player, place);
    }
    expect(await refused(), ['busy']);
    expect(_took.length, made);
    expect(player.said.whereType<Failed>(), isEmpty);
  }, timeout: _long);

  testWidgets('a host that gives a viewer one connection is asked once', (
    tester,
  ) async {
    if (await isTv()) return markTestSkipped('A TV has no such pictures.');
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    final engine = player.engine;
    await player.open(
      RemoteSource(
        uri: mediaUri('one', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      budget: _budget,
    );
    await player.until('playing', (it) => it.clock.playing);
    if (!await _isInHardware(engine)) return markTestSkipped(_inSoftware);
    await tellOrigin('host', {'maxconns': '1'});
    await engine.configure(const EngineOptions(seekPreviews: true));
    Future<Iterable<String>> refused() async => [
      for (final it in await requestsSince(since)) ?it.why,
    ];
    await waitUntil(
      () async => (await refused()).isNotEmpty,
      orSay: () => 'nothing was asked for a picture',
      limit: _second * 60,
    );
    final at = engine.current.clock.now;
    while (engine.current.clock.now < at + _second * 15) {
      expect(await engine.seekPreview(_second * 300, maxWidth: 320), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(await refused(), ['busy']);
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}

final _budget = BufferBudget(
  maxBytes: 64 << 20,
  minBuffer: _second * 15,
  maxBuffer: _second * 35,
  startBuffer: _second * 1.5,
  afterRebuffer: _second * 3,
  backBuffer: Duration.zero,
  diskCacheBytes: 0,
);

/// Whether the device's hardware decodes what [engine] plays.
Future<bool> _isInHardware(PlayerEngine engine) async {
  var stats = await engine.stats();
  await waitUntil(() async {
    stats = await engine.stats();
    return stats.hardwareVideo != null;
  }, orSay: () => 'nobody decodes the film');
  debugPrint(
    'DECODER of the film: ${stats.videoDecoder}, '
    'hardware: ${stats.hardwareVideo}',
  );
  return stats.hardwareVideo!;
}

/// Waits until the film has all that it may hold: for three seconds it gets no
/// further ahead. The budget says how much that is, and where a device is short
/// of memory it is less: on a phone with other apps a quarter of it.
Future<void> _isFull(Harness player) async {
  var most = Duration.zero;
  final stands = Stopwatch()..start();
  await player.until('full', (it) {
    final ahead = it.buffered - it.clock.now;
    if (ahead > most + const Duration(milliseconds: 200)) {
      most = ahead;
      stands.reset();
    }
    return it.state == PlaybackState.ready &&
        ahead >= _second * 10 &&
        stands.elapsed >= _second * 3;
  }, limit: _second * 90);
  debugPrint('FULL with $most ahead: ${(await player.engine.stats()).extra}');
}

/// Has the film go to [place], and waits until it is there.
Future<void> _seek(Harness player, Duration place) async {
  await player.engine.seekTo(place);
  await player.until(
    'at $place',
    (it) =>
        it.state == PlaybackState.ready &&
        (it.clock.now - place).abs() < _second * 3 &&
        it.buffered > place,
    limit: _second * 60,
  );
}

/// The picture of [place] itself, and not one beside it that is there already.
/// [areGone] tells whether nobody makes any more.
Future<Uint8List> _pictureAt(
  PlayerEngine engine,
  Duration place,
  Future<bool> Function() areGone,
) async {
  final before = _took.length;
  await engine.seekPreview(place, maxWidth: 480);
  // One may have been under way, and then this is the next. Or all that is
  // wanted is there.
  await waitUntil(
    () async {
      await Future<void>.delayed(_second);
      return _took.length >= before + 2 || await areGone();
    },
    orSay: () => 'no picture of $place',
    limit: _second * 90,
  );
  return (await engine.seekPreview(place, maxWidth: 480))!;
}

/// Fails unless each of [pictures] shows what the film at [uri] has at its
/// place, and not what comes ten seconds before or after it. The film looks the
/// same again every minute, so two [places] in a row are no whole minutes apart:
/// then the picture of the one is not taken for the other's.
Future<void> _areOf(
  Uri uri,
  List<Duration> places,
  List<Uint8List> pictures,
) async {
  final judging = Stopwatch()..start();
  final frames = await framesOf(uri, [
    for (final place in places) ...[
      place - _second * 10,
      place,
      place + _second * 10,
    ],
  ]);
  debugPrint(
    "TIMING Android's own reader took "
    '${judging.elapsedMilliseconds ~/ frames.length} ms for each',
  );
  final film = await _colours(frames);
  for (final (i, picture) in (await _colours(pictures)).indexed) {
    final distances = [
      for (final it in film.skip(3 * i).take(3)) _distance(picture, it),
    ];
    final nearest = distances.reduce((a, b) => a < b ? a : b);
    debugPrint(
      'TIMING the picture at ${places[i]}: '
      '${[for (final it in distances) it.toStringAsFixed(1)]}',
    );
    expect(distances.indexOf(nearest), 1);
  }
}

/// What a minute of a film was like: how much it had ahead each time that it
/// stood and waited, how many of its frames were shown and dropped, and how
/// many pictures were made beside it. And how many bytes the film might hold.
typedef _Minute = ({
  List<Duration> stops,
  int shown,
  int dropped,
  int pictures,
  int budget,
});

/// Plays the next minute from a full buffer on, over a link that is hardly
/// enough for the film alone. [each] is done twice a second.
Future<_Minute> _onNarrowLink(
  Harness player,
  Future<void> Function(int i) each,
) async {
  final engine = player.engine;
  await tellOrigin('rate', {'kbps': '0'});
  await _isFull(player);
  await tellOrigin('rate', {'kbps': '${_kbps * 1.3 ~/ 1}'});
  final made = _took.length;
  final before = await engine.stats();
  final from = player.said.length;
  final at = engine.current.clock.now;
  for (var i = 0; engine.current.clock.now < at + _second * 60; i++) {
    await each(i);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(i, lessThan(300), reason: 'the film stands');
  }
  final after = await engine.stats();
  return (
    stops: [
      for (final it in _stops(player.said.skip(from)))
        it.buffered - it.clock.anchor,
    ],
    shown: (after.renderedFrames ?? 0) - (before.renderedFrames ?? 0),
    dropped: after.droppedFrames - before.droppedFrames,
    pictures: _took.length - made,
    budget: await player.mayHold(),
  );
}

/// How many milliseconds each picture took that the engine has made so far.
final _took = <int>[];

/// A phone's log forgets its oldest lines within minutes, so nobody can count
/// them later.
Future<void> _readsTheLog() async {
  final log = await Process.start('logcat', ['-s', 'SkyPlayer:D']);
  addTearDown(log.kill);
  final picture = RegExp(r'A picture for the seek bar after (\d+) ms');
  log.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter())
      .listen((line) {
        final took = picture.firstMatch(line)?[1];
        if (took != null) _took.add(int.parse(took));
      });
}

/// Waits until so many are made in all.
Future<void> _areMade(int count) async {
  await waitUntil(
    () => _took.length >= count,
    orSay: () => '${_took.length} are made, and not $count',
    limit: _second * 180,
  );
}

/// Each time the film stood and waited.
Iterable<PlayerSnapshot> _stops(Iterable<Object> said) sync* {
  var before = PlaybackState.ready;
  for (final it in said.whereType<PlayerSnapshot>()) {
    if (it.state == PlaybackState.buffering && before != it.state) yield it;
    before = it.state;
  }
}

bool _isPlayers(String thread) =>
    thread.startsWith('ExoPlayer') && thread != 'ExoPlayer:BackgroundExecutor';

/// What the origin says to one more request for a byte of [uri].
Future<int> _oneMore(Uri uri) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
    final answer = await request.close();
    await answer.drain<void>();
    return answer.statusCode;
  } finally {
    client.close(force: true);
  }
}

/// How many threads players have now. To ask for them holds all of them up for a
/// moment, so nobody asks again at once.
Future<int> _playerThreads() async {
  await Future<void>.delayed(const Duration(milliseconds: 100));
  return (await threads()).where(_isPlayers).length;
}

String _mb(int bytes) => '${bytes >> 20} MB';

Future<Image> _decode(Uint8List picture, {int? width, int? height}) async {
  final codec = await instantiateImageCodec(
    picture,
    targetWidth: width,
    targetHeight: height,
  );
  return (await codec.getNextFrame()).image;
}

/// The colours of each of [pictures], in 32 x 18 places.
Future<List<Uint8List>> _colours(List<Uint8List> pictures) async => [
  for (final it in pictures)
    (await (await _decode(
      it,
      width: 32,
      height: 18,
    )).toByteData())!.buffer.asUint8List(),
];

/// How much two pictures differ, from 0 to 255.
double _distance(Uint8List one, Uint8List other) {
  var sum = 0;
  for (var i = 0; i < one.length; i++) {
    sum += (one[i] - other[i]).abs();
  }
  return sum / one.length;
}

/// The longest time for which Dart had no turn. It runs on the main thread.
final class _Gaps {
  _Gaps() {
    _timer = Timer.periodic(const Duration(milliseconds: 4), (_) => _look());
  }

  late final Timer _timer;
  final _since = Stopwatch()..start();
  var _longest = Duration.zero;

  void _look() {
    if (_since.elapsed > _longest) _longest = _since.elapsed;
    _since.reset();
  }

  /// The longest since it was asked last, or since the beginning.
  Duration lap() {
    _look();
    final longest = _longest;
    _longest = Duration.zero;
    return longest;
  }

  Duration end() {
    _timer.cancel();
    return lap();
  }
}
