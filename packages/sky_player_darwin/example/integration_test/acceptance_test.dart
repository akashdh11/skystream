// NP-00's scenarios that no other file here has, on each route that plays them:
// A01, A02, A13, A14 and A15.
//
// A03 to A05 are in `hls_test.dart`, A06 to A09 and A12 in `mpv_test.dart`, A10,
// A11 and A16 in `recovery_test.dart`. `tool/acceptance/run.sh` runs them all and
// prints the table.
//
// Serve the media from the repository's root, with `tool/qoe/mkaccept.sh`'s set
// among them:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/acceptance_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';
import 'support/memory.dart';

const _second = Duration(seconds: 1);
const _minutes = Timeout(Duration(minutes: 5));

/// A film of ten minutes for each way it can play. A Mac never takes
/// AetherEngine's software route.
final _ways = [
  if (!isSimulator) ('aether.loopback', 'prog.mkv', MediaType.progressive),
  if (Platform.isIOS) ('aether.software', 'prog.mkv', MediaType.progressive),
  ('aether.bypass', 'hls/master.m3u8', MediaType.hls),
  ('mpv', 'dash/manifest.mpd', MediaType.dash),
];

extension on Rig {
  Future<void> goes(
    Origin origin,
    String route,
    String path,
    MediaType type, {
    List<ExternalSubtitle> beside = const [],
    int seconds = 2,
  }) async {
    if (route == 'aether.software') {
      await engine.configure(
        const EngineOptions(decoderMode: DecoderMode.swPlusHw),
      );
    }
    await open(
      RemoteSource(uri: origin.media(path), mediaType: type, subtitles: beside),
    );
    await playsOn(seconds: seconds, limit: _second * 45);
    expect(now.route, route);
  }

  Iterable<TrackInfo> tracks(TrackType type) =>
      engine.tracks.where((it) => it.ref.type == type);

  bool isChosen(TrackRef track) =>
      engine.tracks.any((it) => it.ref == track && it.selected);

  String get line =>
      [...?heard.whereType<CuesChanged>().lastOrNull?.cues.map((it) => it.text)]
          .join('|');
}

void main() {
  startDeviceTests();

  for (final (route, _, _) in _ways.where(
    (it) => it.$1 == 'aether.loopback' || it.$1 == 'aether.software',
  )) {
    testWidgets('A01 on $route: a file plays, seeks and ends', (tester) async {
      final origin = await Origin.start('a01');
      final rig = Rig();
      await rig.show(tester);
      await rig.goes(origin, route, 'prog.mp4', MediaType.progressive);
      await rig.playsOn(seconds: 30, limit: _second * 60);
      await rig.seekAndLand(_second * 300);
      await rig.playsOn(seconds: 2);
      await rig.seekAndLand(_second * 60);
      await rig.playsOn(seconds: 2);
      await rig.seekAndLand(_second * 595);
      await rig.until(
        'it has ended',
        () => rig.now.state == PlaybackState.ended,
      );
      expect(rig.failures, isEmpty);
    }, timeout: _minutes);

    for (final sound in ['ac3', 'eac3']) {
      testWidgets('A02 on $route: HEVC with $sound, the index at the end', (
        tester,
      ) async {
        final origin = await Origin.start('a02$sound');
        final rig = Rig();
        await rig.show(tester);
        await rig.goes(
          origin,
          route,
          'accept/hevc_$sound.mkv',
          MediaType.progressive,
        );
        await rig.playsOn(seconds: 10);
        await rig.seekAndLand(_second * 96);
        await rig.playsOn(seconds: 3);
        expect(rig.failures, isEmpty);
      }, timeout: _minutes);
    }
  }

  for (final (route, path, type) in _ways) {
    // mpv has the same scenario with a file that has two of each, in
    // `mpv_choices_test.dart`: DASH here has one of each.
    if (route != 'mpv') {
      testWidgets('A13 on $route: subtitles and sounds are changed', (
        tester,
      ) async {
        final origin = await Origin.start('a13');
        final rig = Rig();
        await rig.show(tester);
        final beside = ExternalSubtitle(uri: origin.media('subs_spa.srt'));
        await rig.goes(origin, route, path, type, beside: [beside]);

        final texts = rig.tracks(TrackType.text).toList();
        final own = texts.firstWhere((it) => !it.isBeside).ref;
        await rig.engine.selectTrack(own);
        await rig.until(
          'a line of its own shows',
          () => rig.line.startsWith('ENG cue'),
        );
        expect(rig.isChosen(own), isTrue);

        final file = texts.firstWhere((it) => it.isBeside).ref;
        await rig.engine.selectTrack(file);
        await rig.until(
          'a line of the file shows',
          () => rig.line.startsWith('SPA cue'),
        );
        expect(rig.isChosen(file), isTrue);
        await rig.engine.selectTrack(const TrackRef.off(TrackType.text));
        await rig.until('no line is left', () => rig.line.isEmpty);

        final sound = rig
            .tracks(TrackType.audio)
            .firstWhere((it) => !it.selected);
        await rig.engine.selectTrack(sound.ref);
        await rig.until('the other sound plays', () => rig.isChosen(sound.ref));
        await rig.playsOn(seconds: 3);
        expect(rig.isChosen(sound.ref), isTrue);
        expect(rig.failures, isEmpty);
      }, timeout: _minutes);
    }

    testWidgets('A14 on $route: speed, volume, pause and play', (tester) async {
      final origin = await Origin.start('a14');
      final rig = Rig();
      await rig.show(tester);
      await rig.goes(origin, route, path, type);
      await rig.engine.setRate(1.5);
      await rig.until('it is faster', () => rig.now.clock.rate == 1.5);
      await rig.playsOn();
      final (from, watch) = (rig.place, Stopwatch()..start());
      await Future<void>.delayed(_second * 8);
      final speed =
          (rig.place - from).inMilliseconds / watch.elapsedMilliseconds;
      debugPrint('ACCEPT A14 $route: ${speed.toStringAsFixed(3)}');
      // mpv tells the place by its picture. A simulator decodes that by itself,
      // and too slowly for this speed.
      final isSlow = isSimulator && route == 'mpv';
      expect(speed, isSlow ? greaterThan(1.1) : closeTo(1.5, 0.08));

      await rig.engine.setVolume(0.3);
      await rig.until('it is softer', () => rig.now.volume == 0.3);
      await rig.engine.pause();
      await rig.until('it is paused', () => rig.now.paused && rig.isReady);
      await rig.staysPaused(rig.place);
      await rig.engine.setRate(1);
      await rig.engine.play();
      await rig.playsOn(seconds: 2);
      expect(rig.now.volume, 0.3);
      expect(rig.failures, isEmpty);
    }, timeout: _minutes);

    // On a Mac what is lost lifts the lowest reading of the last ten films,
    // whichever of them happens to leave more behind.
    final films = isSimulator ? 10 : 40;
    testWidgets('A15 on $route: $films times in a row, and nothing is lost', (
      tester,
    ) async {
      final rig = Rig();
      await rig.show(tester);
      final after = <Memory>[];
      final before = await Holdings.now();
      late Holdings early, left;
      for (var i = 0; i < films; i++) {
        final origin = await Origin.start('a15x$i');
        await rig.goes(origin, route, path, type, seconds: 1);
        // Else a class with a new name would be gone for ever.
        if (i == 0) (await Holdings.now()).expectFilm(route, before);
        await rig.engine.stop();
        await rig.until(
          'it is idle',
          () => rig.now.state == PlaybackState.idle,
        );
        await waitUntil(
          'nothing of film $i is left',
          () async => (left = await Holdings.now()).ofFilms(before).isEmpty,
          seen: () => '${left.ofFilms(before)}',
        );
        if (i == 2) early = left;
        if (_made > 0) take(_made << 20, mapped: _isMapped);
        after.add(await Memory.now());
      }
      final last = after.skip(isSimulator ? 9 : 30);
      final held = last.map((it) => it.held).reduce(min);
      debugPrint(
        'ACCEPT A15 $route: $held MB after ${after.first.held}, '
        'held/footprint: $after, ${left.sockets}',
      );
      // Some of AetherEngine's own take up to a second more to go.
      await waitUntil(
        'there is no more of anything than after the third film',
        () async => (left = await Holdings.now()).moreThan(early).isEmpty,
        seen: () => '${left.moreThan(early)}',
      );
      expect(held, lessThan(after.first.held * 1.2));
      final footprints = after.map((it) => it.footprint);
      if (isSimulator) {
        // iOS ends an app by its footprint, whatever of it is free.
        expect(footprints.last, lessThan(footprints.first * 1.2));
      } else {
        // What malloc keeps for later has an end too. An app for Intel was only
        // measured under Rosetta, which takes much for itself.
        final isIntel = Abi.current() == Abi.macosX64;
        final written = (await const SkyPlayerDarwinDiagnostics().written())!;
        final much = {
          for (final MapEntry(key: use, value: bytes) in written.entries)
            if (bytes >> 20 > 2) use: bytes >> 20,
        };
        debugPrint('ACCEPT A15 $route: written to, in MB by use: $much');
        expect(footprints.reduce(max), lessThanOrEqualTo(isIntel ? 1000 : 450));
      }
      expect(rig.failures, isEmpty);

      final closing = Stopwatch()..start();
      await rig.dispose();
      await waitUntil(
        'the player is gone, and the last connection',
        () async =>
            (left = await Holdings.now()).ofPlayers == 0 &&
            left.sockets.length <= before.sockets.length,
        limit: _second * 90,
        seen: () => '${left.ofPlayers} players, ${left.sockets}',
      );
      debugPrint('ACCEPT A15 $route: closed after ${closing.elapsed}');
    }, timeout: _minutes);
  }
}

/// A loss of so many MB with each film, to see A15 red:
/// `--dart-define=A15_LOSES=2`, and `A15_MAPPED=true` for memory that isn't
/// malloc's.
const _made = int.fromEnvironment('A15_LOSES');
const _isMapped = bool.fromEnvironment('A15_MAPPED');

extension on TrackInfo {
  /// A file beside the film, and no part of it.
  bool get isBeside => flags.contains(TrackFlag.external);
}
