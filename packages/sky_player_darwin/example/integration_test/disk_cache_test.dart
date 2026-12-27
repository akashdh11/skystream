// What films hold on the disk, what "Clear cache" takes of it, and what is left
// for who opens a film again.
//
// Started as `files_test.dart` says.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

/// AetherEngine's folders. Each film has one of its own in there.
const _homes = ['aether-segments', 'aether-software-packets'];

const _diagnostics = SkyPlayerDarwinDiagnostics();

/// The file that whoever plays the film has a lock on.
const _marker = 'session.lock';

/// In kbit/s. Without a limit a server on this very device is read so fast that
/// the answer about the file may come too late.
const _line = 40000;

void main() {
  startDeviceTests();

  testWidgets('it is counted, and emptied around the film that plays', (
    tester,
  ) async {
    final folder = await _diagnostics.temporaryFolder();
    // As an app leaves it that was ended in the middle of a film.
    final left = [
      for (final home in _homes) Directory('$folder/$home/left-by-this-test'),
    ];
    for (final it in left) {
      it.createSync(recursive: true);
      File('${it.path}/$_marker').createSync();
      File('${it.path}/film').writeAsBytesSync(List.filled(1 << 20, 1));
    }
    addTearDown(() {
      for (final it in left) {
        if (it.existsSync()) it.deleteSync(recursive: true);
      }
    });
    expect(
      await SkyPlayerDarwin.diskCacheBytes(),
      greaterThanOrEqualTo(2 << 20),
    );

    // One that ended at once, and whoever else ran on this device.
    await SkyPlayerDarwin.clearDiskCache();
    expect(left.where((it) => it.existsSync()), isEmpty);
    expect(await SkyPlayerDarwin.diskCacheBytes(), 0);

    final origin = await Origin.start('disk');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('accept/prog_20m.mp4'));
    await rig.playsOn();
    await waitUntil(
      'the film has some on the disk',
      () async => await SkyPlayerDarwin.diskCacheBytes() > 4 << 20,
    );
    // Without it the film would lose its part here, or a crash's would stay.
    final films = [
      for (final home in _homes)
        if (Directory('$folder/$home') case final it when it.existsSync())
          ...it.listSync(),
    ];
    expect(films, isNotEmpty);
    for (final it in films) {
      expect(File('${it.path}/$_marker').existsSync(), isTrue);
    }

    await SkyPlayerDarwin.clearDiskCache();
    expect(await SkyPlayerDarwin.diskCacheBytes(), greaterThan(4 << 20));
    await rig.playsOn();
    await rig.seekAndLand(Duration.zero);
    await rig.playsOn();
    expect(rig.failures, isEmpty);

    // The software route keeps nothing.
    await rig.engine.stop();
    if (!isSimulator) {
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(await SkyPlayerDarwin.diskCacheBytes(), greaterThan(4 << 20));
      await SkyPlayerDarwin.clearDiskCache();
    }
    await waitUntil(
      'its part has gone',
      () async => await SkyPlayerDarwin.diskCacheBytes() == 0,
    );
  });

  /// Plays [film] at half a minute, and closes it. Answers with the place.
  Future<Duration> leaves(WidgetTester tester, PlaybackSource film) async {
    final rig = Rig();
    await rig.show(tester);
    await rig.open(film);
    await rig.playsOn();
    await rig.seekAndLand(const Duration(seconds: 30));
    await rig.playsOn(seconds: 2);
    final place = rig.place;
    await rig.engine.stop();
    await rig.dispose();
    await waitUntil(
      'its part is kept',
      () async => await SkyPlayerDarwin.diskCacheBytes() > 4 << 20,
    );
    // The server is asked for the file's marks meanwhile.
    await Future<void>.delayed(const Duration(seconds: 1));
    return place;
  }

  /// Opens it there again. Whether it went on from what was kept.
  Future<bool> goesOnFromIt(
    WidgetTester tester,
    PlaybackSource film,
    Duration place,
  ) async {
    const word = '[SegmentCache] adopted';
    Future<int> said() async => (await _diagnostics.countInLog([word]))![word]!;
    final before = await said();
    final rig = Rig();
    await rig.show(tester);
    // The app has learnt how large it is, and gives it other bytes.
    await rig.engine.open(
      film,
      start: place,
      budget: const BufferBudget(
        maxBytes: 90 << 20,
        minBuffer: Duration(seconds: 15),
        maxBuffer: Duration(seconds: 60),
        startBuffer: Duration(seconds: 1),
        afterRebuffer: Duration(seconds: 3),
        backBuffer: Duration(seconds: 30),
        diskCacheBytes: 0,
      ),
    );
    await rig.playsOn(seconds: 3);
    expect(rig.place, greaterThan(place));
    expect(rig.failures, isEmpty);
    await rig.engine.stop();
    await rig.dispose();
    return await said() > before;
  }

  testWidgets(
    'a film that is opened again goes on from it, unless it is forgotten',
    (tester) async {
      final origin = await Origin.start('again');
      await origin.tell('rate', {'kbps': _line});
      final film = origin.film('accept/prog_20m.mp4');
      final place = await leaves(tester, film);
      expect(await goesOnFromIt(tester, film, place), isTrue);

      await waitUntil(
        'it is kept once more',
        () async => await SkyPlayerDarwin.diskCacheBytes() > 4 << 20,
      );
      await SkyPlayerDarwin.forgetLastFilm();
      expect(await SkyPlayerDarwin.diskCacheBytes(), 0);
      expect(await goesOnFromIt(tester, film, place), isFalse);
    },
    skip: isSimulator,
  );

  testWidgets(
    'it goes when memory is short and with a film for mpv, and through the '
    'relay none is kept',
    (tester) async {
      final origin = await Origin.start('not-kept');
      final film = origin.film('accept/prog_20m.mp4');
      await leaves(tester, film);
      await _diagnostics.runLowOnMemory();
      expect(await SkyPlayerDarwin.diskCacheBytes(), 0);

      await leaves(tester, film);
      addTearDown(() => _diagnostics.sendAllToMpv(false));
      await _diagnostics.sendAllToMpv(true);
      final other = Rig();
      await other.show(tester);
      await other.open(origin.film('prog.mkv'));
      await other.playsOn();
      expect(other.now.route, 'mpv');
      expect(await SkyPlayerDarwin.diskCacheBytes(), 0);
      await other.engine.stop();
      await other.dispose();
      await _diagnostics.sendAllToMpv(false);

      addTearDown(() => _diagnostics.relayAll(false));
      await _diagnostics.relayAll(true);
      final relayed = Rig();
      await relayed.show(tester);
      // The device's own server needs no relay, and by this name it is another.
      final elsewhere = origin.media('accept/prog_20m.mp4');
      await relayed.open(
        RemoteSource(
          uri: elsewhere.replace(host: 'film.localhost'),
          mediaType: MediaType.progressive,
        ),
      );
      await relayed.playsOn();
      expect(await SkyPlayerDarwin.diskCacheBytes(), greaterThan(0));
      await relayed.engine.stop();
      // The engine clears up, or keeps something, a moment later.
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(await SkyPlayerDarwin.diskCacheBytes(), 0);
    },
    skip: isSimulator,
  );

  testWidgets('another file at the same address is loaded anew', (
    tester,
  ) async {
    final origin = await Origin.start('replaced');
    await origin.tell('rate', {'kbps': _line});
    var file = origin.media('accept/prog_20m.mp4');
    final address = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => address.close(force: true));
    address.listen((request) {
      request.response
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, '$file')
        ..contentLength = 0;
      unawaited(request.response.close());
    });
    final film = RemoteSource(
      uri: Uri.parse('http://127.0.0.1:${address.port}/film.mp4'),
      mediaType: MediaType.progressive,
    );
    final place = await leaves(tester, film);
    expect(await goesOnFromIt(tester, film, place), isTrue);
    await Future<void>.delayed(const Duration(seconds: 2));
    // As large as before, and with another ETag.
    file = origin.media('as/etagflip=1/accept/prog_20m.mp4');
    expect(await goesOnFromIt(tester, film, place), isFalse);
  }, skip: isSimulator);

  // 4K at 21 Mbit/s with a keyframe every ten seconds. The engine counts what
  // lies ahead in parts and takes each for four seconds, so by their number five
  // minutes of it, 800 MB, would come.
  testWidgets('a film in long parts takes no more room than it was given', (
    tester,
  ) async {
    const room = 300;
    await SkyPlayerDarwin.clearDiskCache();
    final origin = await Origin.start('long-parts');
    final rig = Rig();
    await rig.show(tester);
    await rig.engine.open(
      RemoteSource(
        uri: origin.media('as/long=20/big4k.mp4'),
        mediaType: MediaType.progressive,
      ),
      budget: const BufferBudget(
        maxBytes: 200 << 20,
        minBuffer: Duration(seconds: 15),
        maxBuffer: Duration(seconds: 120),
        startBuffer: Duration(seconds: 1),
        afterRebuffer: Duration(seconds: 3),
        backBuffer: Duration(seconds: 30),
        diskCacheBytes: (room - 200) << 20,
      ),
    );
    await rig.playsOn();
    Future<int> held() async => await SkyPlayerDarwin.diskCacheBytes() >> 20;
    await waitUntil(
      'it has all that it may have',
      () async => await held() > room - 30,
    );
    var most = 0;
    for (final since = Stopwatch()..start(); since.elapsed.inSeconds < 20;) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      most = max(most, await held());
    }
    final now = rig.now;
    debugPrint(
      'LONG PARTS $most MiB at the most, '
      '${(now.buffered - now.clock.now).inSeconds} s ahead',
    );
    // Beyond it: the part that was on its way as the room was full, and two that
    // have been played, of 26 MB each.
    expect(most, lessThan(room + 80));
    expect(rig.failures, isEmpty);
    await rig.playsOn();
  }, skip: isSimulator);

  testWidgets('with little room on it a film plays and leaves it alone', (
    tester,
  ) async {
    await _diagnostics.leaveFree(1 << 50);
    addTearDown(() => _diagnostics.leaveFree(null));
    final origin = await Origin.start('no-room');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('accept/prog_20m.mp4'));
    await rig.playsOn(seconds: 3);
    // The software route takes no more than a quarter of what is free.
    expect(rig.now.route, isSimulator ? 'aether.software' : 'mpv');
    if (!isSimulator) expect(await SkyPlayerDarwin.diskCacheBytes(), 0);
    // One word that the engine has changed, as always.
    expect(rig.failures.map((it) => it.recoverable), [if (!isSimulator) true]);
    expect(rig.states, isNot(contains(PlaybackState.failed)));
  });
}
