// "Live" is said of a stream that is known to have no end, and of nothing else:
// not of a film whose length nobody knows, and not of a file that is no film.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/endless_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/channel.dart';
import 'support/endless.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

/// Nobody has said whether it is a channel.
RemoteSource _source(Uri uri, [MediaType type = MediaType.progressive]) =>
    RemoteSource(uri: uri, mediaType: type);

Future<Rig> _open(
  WidgetTester tester,
  RemoteSource source, {
  Duration? start,
}) async {
  final rig = Rig();
  await rig.show(tester);
  await rig.open(source, start: start);
  return rig;
}

extension on Rig {
  void expectNeverLive() =>
      expect(snapshots.where((it) => it.isLive), isEmpty, reason: 'live');
}

void main() {
  startDeviceTests();

  testWidgets('a file that is no film fails, and is never live', (
    tester,
  ) async {
    final origin = await Origin.start('no-film');
    final endless = await Endless.open(origin)
      ..wait = _second ~/ 2;
    final rig = await _open(tester, _source(endless.pack));
    await rig.untilFailed();
    rig.expectNeverLive();
    expect(rig.states, isNot(contains(PlaybackState.ready)));
  });

  testWidgets('a film without a length is never live', (tester) async {
    final origin = await Origin.start('no-length');
    final endless = await Endless.open(origin);
    for (final (what, uri) in [
      ('MKV', endless.film(hasRanges: true)),
      ('MKV without a size', endless.film(hasRanges: false)),
      ('TS without a size', endless.recording),
    ]) {
      final rig = await _open(tester, _source(uri));
      // There it begins at its start: what it has played before says nothing.
      if (uri == endless.recording) {
        await rig.until('mpv has it', () => rig.now.route == 'mpv');
      }
      await rig.playsOn(seconds: 30, limit: const Duration(seconds: 60));
      // Where AVPlayer can't do without a length the film moves to mpv.
      expect(
        rig.failures.where((it) => !it.recoverable),
        isEmpty,
        reason: what,
      );
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  testWidgets('a film whose playlist has no last line is never live', (
    tester,
  ) async {
    final origin = await Origin.start('no-end');
    final endless = await Endless.open(origin);
    for (final (what, uri, start) in [
      ('listed', endless.listed, _second * 35),
      ('growing', endless.growing, null),
    ]) {
      final rig = await _open(
        tester,
        _source(uri, MediaType.hls),
        start: start,
      );
      await rig.playsOn(seconds: 15, limit: const Duration(seconds: 40));
      if (uri == endless.listed) {
        // Nothing but its standstill says that this is all of it.
        await rig.until(
          'it is over',
          () => rig.now.state == PlaybackState.ended,
        );
        expect(rig.now.duration, closeToTime(_second * 60, _second));
      }
      expect(rig.failures, isEmpty, reason: what);
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  testWidgets('one that is still being made goes back and forward in what is '
      'there', (tester) async {
    final origin = await Origin.start('in-the-making');
    final endless = await Endless.open(origin);
    // More than there is of it by now.
    final rig = await _open(
      tester,
      _source(endless.growing, MediaType.hls),
      start: _second * 1800,
    );
    await rig.until('it plays', () => rig.plays);
    final first = rig.now;
    debugPrint(
      'ENDLESS plays at ${rig.place}, '
      '${first.seekableStart} to ${first.seekableEnd}',
    );
    expect(rig.place, greaterThan(_second * 30));
    expect(first.isSeekable, isTrue);
    expect(first.duration, Duration.zero);
    expect(first.seekableStart, closeToTime(Duration.zero, _second));
    expect(first.seekableEnd, greaterThan(_second * 35));
    await rig.engine.seekTo(_second * 10);
    await rig.until(
      'it is back',
      () => rig.plays && rig.place > _second * 11 && rig.place < _second * 25,
    );
    final end = rig.now.seekableEnd!;
    await rig.engine.seekTo(_second * 3600);
    await rig.until(
      'it is at the last part',
      () => rig.plays && rig.place > end,
    );
    expect(rig.place, lessThan(end + _second * 25));
    await rig.playsOn(seconds: 5);
    expect(rig.failures, isEmpty);
    rig.expectNeverLive();
  });

  testWidgets('on mpv it goes where it has been', (tester) async {
    final origin = await Origin.start('in-the-making-mpv');
    final endless = await Endless.open(origin);
    final rig = await _open(
      tester,
      _source(endless.listedForMpv('hevc'), MediaType.hls),
    );
    await rig.until('mpv plays', () => rig.now.route == 'mpv' && rig.plays);
    await rig.playsOn(seconds: 6);
    debugPrint(
      'ENDLESS on mpv at ${rig.place}, '
      '${rig.now.seekableStart} to ${rig.now.seekableEnd} of ${rig.now.duration}',
    );
    expect(rig.now.isSeekable, isTrue);
    await rig.engine.seekTo(_second * 2);
    await rig.until(
      'it is back',
      () => rig.plays && rig.place > _second * 3 && rig.place < _second * 6,
    );
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
    rig.expectNeverLive();
  });

  testWidgets('a film whose playlist has no last line begins at its start', (
    tester,
  ) async {
    final origin = await Origin.start('from-start');
    final endless = await Endless.open(origin);
    for (final (uri, type, start) in [
      (endless.listed, MediaType.hls, null),
      (endless.listed, MediaType.hls, Duration.zero),
      (endless.listed, MediaType.hls, _second * 25),
      (endless.growing, MediaType.hls, Duration.zero),
      (endless.counted, MediaType.hls, null),
      // An address that doesn't look like a playlist's.
      (endless.listed, MediaType.progressive, null),
    ]) {
      final rig = await _open(tester, _source(uri, type), start: start);
      await rig.playsOn();
      final first = rig.snapshots.firstWhere(
        (it) => it.state == PlaybackState.ready,
      );
      debugPrint('ENDLESS asked for $start, ready at ${first.clock.anchor}');
      final place = start ?? Duration.zero;
      expect(first.clock.anchor, closeToTime(place, _second * 2));
      expect(rig.place, lessThan(place + _second * 8));
      expect(rig.failures, isEmpty);
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  testWidgets('so does one that counts its parts from 5, and it ends', (
    tester,
  ) async {
    final origin = await Origin.start('counted');
    final endless = await Endless.open(origin);
    for (final place in [Duration.zero, _second * 40]) {
      final rig = await _open(
        tester,
        _source(endless.counted, MediaType.hls),
        start: place,
      );
      await rig.until('it plays', () => rig.plays);
      debugPrint('ENDLESS counted, asked for $place, plays at ${rig.place}');
      expect(rig.place, closeToTime(place, _second * 2));
      await rig.until(
        'it is over',
        () => rig.now.state == PlaybackState.ended,
        limit: _second * 100,
      );
      expect(rig.place, closeToTime(_second * 60, _second * 2));
      expect(rig.failures, isEmpty);
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  // Its playlist has let go of thousands of parts before anybody came. That says
  // nothing yet, but a moment later it lets go of one more.
  testWidgets('a channel that nobody has called one goes to its edge', (
    tester,
  ) async {
    final origin = await Origin.start('to-its-edge');
    for (final (length, start) in [
      (20, null),
      (20, Duration.zero),
      (20, _second * 40),
      (5, null),
    ]) {
      final channel = await Channel.open(
        origin.media,
        length: length,
        first: 5000,
      );
      final rig = await _open(
        tester,
        _source(channel.uri, MediaType.hls),
        start: start,
      );
      final clock = Stopwatch()..start();
      await rig.until('it is live', () => rig.now.isLive, limit: _second * 40);
      final first = rig.snapshots.firstWhere(
        (it) => it.state == PlaybackState.ready,
      );
      final since = clock.elapsed;
      expect(first.isLive, isFalse, reason: 'nobody can know it yet');
      final place = start ?? Duration.zero;
      expect(first.clock.anchor, closeToTime(place, _second * 2));
      await rig.until('it is at its edge', () => rig.now.atLiveEdge);
      debugPrint(
        'ENDLESS channel of $length parts, asked for $start: live after $since, '
        'from ${first.clock.anchor} to ${rig.place}, '
        '${rig.now.liveOffset} behind',
      );
      if (length == 20) {
        // Two minutes long, and it plays a few parts before its end.
        expect(rig.place, greaterThan(_second * 80));
      }
      await rig.playsOn(seconds: 12, limit: _second * 40);
      expect(rig.now.isLive && rig.now.atLiveEdge, isTrue);
      expect(rig.failures, isEmpty);
      await rig.dispose();
      await channel.close();
    }
  });

  // Its playlist has let go of nothing yet, so it may be a film. That it begins
  // again says what it is.
  testWidgets('a young channel whose encoder starts anew goes on', (
    tester,
  ) async {
    final origin = await Origin.start('young-anew');
    for (final (what, reusesAddresses, first) in [
      // AVPlayer refuses such a playlist, and reads it no more.
      ('other addresses', false, 0),
      // Here its clock runs on over a standing picture.
      ('the same addresses', true, 0),
      ('smaller numbers', true, 50),
    ]) {
      final channel = await Channel.open(
        origin.media,
        length: 7,
        isYoung: true,
        reusesAddresses: reusesAddresses,
        first: first,
      );
      final rig = await _open(tester, _source(channel.uri, MediaType.hls));
      await rig.until('it plays', () => rig.plays);
      // From its beginning on, the picture as well as the clock.
      expect(
        channel.asked.where((it) => it.path.startsWith('v480/$first/')),
        isNotEmpty,
        reason: what,
      );
      await rig.until('it has played', () => rig.place > _second * 10);
      expect(rig.now.isLive, isFalse, reason: 'nobody can know it yet');
      channel.startsAnew();
      final clock = Stopwatch()..start();
      // Only the time that passes would show it after more than a minute.
      await rig.until('it is live', () => rig.now.isLive, limit: _second * 25);
      final since = clock.elapsed;
      // It has half a minute to play before.
      await rig.until(
        'it is at its edge',
        () => rig.now.atLiveEdge,
        limit: _second * 60,
      );
      debugPrint(
        'ENDLESS young, $what: live after $since, at its edge after '
        '${clock.elapsed}',
      );
      await rig.playsOn(seconds: 15, limit: _second * 40);
      expect(rig.now.isLive && rig.now.atLiveEdge, isTrue, reason: what);
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      await rig.dispose();
      await channel.close();
    }
  });

  // The engine reads it by itself, from its edge on. A film would have to go to
  // mpv from there, and a channel must not.
  testWidgets('nor does one in HEVC leave its engine', (tester) async {
    final origin = await Origin.start('hevc-channel');
    final channel = await Channel.open(
      origin.media,
      picture: 'formats/hevc_ts',
      parts: 10,
      first: 5000,
    );
    addTearDown(channel.close);
    final rig = await _open(tester, _source(channel.picture, MediaType.hls));
    await rig.until('it is live', () => rig.now.isLive, limit: _second * 40);
    await rig.playsOn(seconds: 12, limit: _second * 40);
    debugPrint('ENDLESS HEVC channel: ${rig.now.route} at ${rig.place}');
    expect(rig.now.route, anyOf('aether.loopback', 'aether.software'));
    expect(rig.now.atLiveEdge, isTrue);
    expect(rig.failures, isEmpty);
  });

  testWidgets('such a film keeps its place behind a break', (tester) async {
    final origin = await Origin.start('keeps-place');
    final endless = await Endless.open(origin);
    final rig = await _open(
      tester,
      _source(endless.growing, MediaType.hls),
      start: _second * 20,
    );
    await rig.playsOn();
    await origin.tell('drop', {'secs': 75});
    await rig.until(
      'it stands',
      () => rig.now.state == PlaybackState.buffering,
      limit: _second * 90,
    );
    final place = rig.place;
    await rig.playsOn(limit: _second * 120);
    debugPrint('ENDLESS stood at $place, plays at ${rig.place}');
    expect(rig.place, greaterThan(place - _second * 3));
    expect(rig.place, lessThan(place + _second * 12));
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
    rig.expectNeverLive();
  });

  // As a channel it would begin with the last that has come, and never end.
  // Without a place AVPlayer takes it for a channel first, until more has come
  // than any channel has.
  testWidgets('a film without a size begins at its start, and ends', (
    tester,
  ) async {
    final origin = await Origin.start('no-size');
    final endless = await Endless.open(origin);
    for (final start in [Duration.zero, null]) {
      final rig = await _open(tester, _source(endless.recording), start: start);
      final clock = Stopwatch()..start();
      await rig.until(
        'mpv plays it',
        () => rig.now.route == 'mpv' && rig.plays,
      );
      debugPrint(
        'ENDLESS without a size, asked for $start: '
        'plays at ${rig.place} after ${clock.elapsed}',
      );
      expect(rig.place, lessThan(_second * 3));
      await rig.until(
        'it is over',
        () => rig.now.state == PlaybackState.ended,
        limit: _second * 80,
      );
      expect(rig.place, closeToTime(_second * 60, _second * 2));
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  // FFmpeg takes it for a channel and would begin near its end.
  testWidgets('on mpv such a film begins at its place too', (tester) async {
    final origin = await Origin.start('from-start-mpv');
    final endless = await Endless.open(origin);
    for (final (format, uri, start) in [
      ('hevc', endless.listedForMpv('hevc'), null),
      ('hevc', endless.listedForMpv('hevc'), Duration.zero),
      ('hevc', endless.listedForMpv('hevc'), _second * 25),
      ('hevc from 5', endless.countedForMpv('hevc'), null),
      // The Mac's AVPlayer has a decoder for it.
      if (Platform.isIOS) ('mpeg2', endless.listedForMpv('mpeg2'), null),
    ]) {
      final rig = await _open(
        tester,
        _source(uri, MediaType.hls),
        start: start,
      );
      await rig.until('mpv plays', () => rig.now.route == 'mpv' && rig.plays);
      debugPrint(
        'ENDLESS $format on mpv, asked for $start, plays at ${rig.place}',
      );
      final place = start ?? Duration.zero;
      expect(rig.place, greaterThanOrEqualTo(place - _second));
      expect(rig.place, lessThan(place + _second * 12));
      await rig.playsOn(seconds: 5);
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  // mpv only waits there for more. Close to its end the list has to stand still
  // for a while first.
  testWidgets('on mpv such a film ends too', (tester) async {
    final origin = await Origin.start('ends-mpv');
    final endless = await Endless.open(origin);
    for (final start in [_second * 30, _second * 55]) {
      final rig = await _open(
        tester,
        _source(endless.listedForMpv('hevc'), MediaType.hls),
        start: start,
      );
      await rig.until('mpv plays', () => rig.now.route == 'mpv' && rig.plays);
      final told = rig.failures.length;
      await rig.until(
        'it is over',
        () => rig.now.state == PlaybackState.ended,
        limit: _second * 45,
      );
      debugPrint('ENDLESS on mpv from $start ends at ${rig.place}');
      expect(rig.place, closeToTime(_second * 60, _second * 2));
      expect(rig.now.duration, closeToTime(_second * 60, _second * 2));
      // Behind the move to mpv nothing went wrong.
      expect(rig.failures, hasLength(told));
      rig.expectNeverLive();
      await rig.dispose();
    }
  });

  testWidgets('on mpv one can jump in such a film', (tester) async {
    final endless = await Endless.open(await Origin.start('jumps-mpv'));
    final rig = await _open(
      tester,
      _source(endless.listedForMpv('hevc'), MediaType.hls),
    );
    await rig.until('mpv plays', () => rig.now.route == 'mpv' && rig.plays);
    await rig.playsOn(seconds: 2);
    debugPrint('ENDLESS on mpv: seekable ${rig.now.isSeekable}');
    for (final place in [_second * 40, _second * 10]) {
      final watch = Stopwatch()..start();
      await rig.engine.seekTo(place);
      await rig.until(
        'it plays at $place',
        () =>
            rig.plays &&
            rig.place >= place - _second &&
            rig.place < place + _second * 8,
        limit: _second * 20,
      );
      debugPrint('ENDLESS on mpv: at ${rig.place} after ${watch.elapsed}');
      await rig.playsOn(seconds: 2);
    }
    expect(rig.now.isSeekable, isTrue);
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
    rig.expectNeverLive();
  });

  // AetherEngine lets go of it after 15 s, and by itself it would come back to
  // its end.
  testWidgets('such a film is where it was after a long time away', (
    tester,
  ) async {
    final origin = await Origin.start('long-away');
    final endless = await Endless.open(origin);
    const diagnostics = SkyPlayerDarwinDiagnostics();
    for (final (uri, start, seconds) in [
      (endless.listed, null, 3),
      (endless.counted, null, 3),
      // By then it is where the film had no picture yet when it was opened.
      (endless.growing, _second * 50, 20),
    ]) {
      final rig = await _open(
        tester,
        _source(uri, MediaType.hls),
        start: start,
      );
      await rig.playsOn(seconds: seconds, limit: _second * 40);
      await diagnostics.goAway();
      await rig.until('it stands', () => rig.now.paused);
      final place = rig.place;
      await Future<void>.delayed(_second * 20);
      await diagnostics.comeBack();
      await rig.playsOn();
      debugPrint('ENDLESS left at $place, plays at ${rig.place}');
      expect(rig.place, greaterThanOrEqualTo(place - _second));
      expect(rig.place, lessThan(place + _second * 10));
      expect(rig.failures, isEmpty);
      rig.expectNeverLive();
      await rig.dispose();
    }
  }, skip: !Platform.isIOS);

  testWidgets('opened in a pause it stands at its start', (tester) async {
    final origin = await Origin.start('in-a-pause');
    final endless = await Endless.open(origin);
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_source(endless.listed, MediaType.hls), autoPlay: false);
    await rig.until('it is there', () => rig.now.state == PlaybackState.ready);
    expect(rig.place, closeToTime(Duration.zero, _second));
    await Future<void>.delayed(_second * 3);
    expect(rig.place, closeToTime(Duration.zero, _second));
    await rig.engine.play();
    await rig.playsOn();
    expect(rig.place, lessThan(_second * 8));
    expect(rig.failures, isEmpty);
    rig.expectNeverLive();
  });

  testWidgets('a film without a length has an end', (tester) async {
    final origin = await Origin.start('has-an-end');
    final endless = await Endless.open(origin);
    final rig = await _open(
      tester,
      _source(endless.film(hasRanges: true)),
      start: const Duration(minutes: 9, seconds: 45),
    );
    await rig.playsOn();
    expect(rig.place, greaterThan(const Duration(minutes: 9, seconds: 40)));
    await rig.until(
      'it is over',
      () => rig.now.state == PlaybackState.ended,
      limit: _second * 60,
    );
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
    rig.expectNeverLive();
  });

  testWidgets('a channel that nobody has called one is found out', (
    tester,
  ) async {
    final origin = await Origin.start('found-out');
    final endless = await Endless.open(origin);
    final moved = await Channel.open(origin.media);
    addTearDown(moved.close);
    for (final (what, source) in [
      ('transport stream', _source(endless.channel)),
      ('playlist', _source(moved.uri, MediaType.hls)),
      ('whole playlist', _source(endless.young, MediaType.hls)),
    ]) {
      final rig = await _open(tester, source);
      await rig.playsOn();
      await rig.until(
        'it is live',
        () => rig.now.isLive,
        limit: const Duration(minutes: 4),
      );
      debugPrint('ENDLESS $what: live at ${rig.place}');
      await rig.playsOn(seconds: 25, limit: const Duration(seconds: 60));
      expect(rig.now.isLive, isTrue, reason: what);
      await rig.dispose();
    }
  });
}
