import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/test_server.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// E01 and E02 of the engine's plan (NP-04, Task 23): nothing of a film is lost
/// when its server goes away for a while, or its connections do.
///
/// A server that hangs is among the rules, as is the film after connections that
/// died, and one that cuts every connection is A16.
///
/// And E07: a channel goes on over a line that gets too slow for what plays.
final outages = [
  for (final film in _films) ...[
    Check('E01 a server gone for half a minute, $film', minutes: 2, (it) async {
      final line = await _playsOver(it, film);
      await line.goAway();
      final gone = waitFor(30000);
      // The film has its ten seconds in hand, and what lies in the sockets on the
      // way: that was more than half a minute once.
      await it.until('it stands', () => it.failures.isNotEmpty, atMost: 60);
      final at = it.position;
      await gone;
      await line.comeBack();
      final took = await it.until(
        'it plays again',
        () => it.now.clock.playing && it.position > at,
      );
      await it.playsOn(20);
      expect(it.failures, hasLength(1));
      await _lostNothing(it);
      return {'at': at, 'back': took};
    }),
    Check('E01 ten seconds of 503, $film', minutes: 2, (it) async {
      final line = await _playsOver(it, film);
      await askTestServer('/_control/status?code=503&secs=90');
      line.hangUp();
      // Ten seconds from the first request it refuses: what the film has in hand
      // can last for longer than that.
      final since = Stopwatch()..start();
      while (!(await it.asked()).any((it) => it.status == 503)) {
        if (since.elapsed.inSeconds > 60) fail('It asks for nothing more.');
        await waitFor(250);
      }
      await waitFor(10000);
      await askTestServer('/_control/reset');
      await it.playsOn(20);
      await _lostNothing(it);
      return {'told': it.failures.length};
    }),
    Check(
      'E01 connections die while it plays and in a pause, $film',
      minutes: 2,
      (it) async {
        final line = await _playsOver(it, film);
        line.cut();
        await it.playsOn(18);
        await it.player.pause();
        await it.until('it pauses', () => it.now.paused);
        line.cut();
        await waitFor(3000);
        await it.player.play();
        await it.playsOn(18);
        await _lostNothing(it);
        return {'stood': it.stoodFor};
      },
    ),
    Check('E01 connections die right after a seek, $film', minutes: 2, (
      it,
    ) async {
      final line = await _playsOver(it, film);
      it.seek(300).ignore();
      line.cut();
      final took = await it.untilAt(300, atMost: 40);
      it.forget();
      await it.playsOn(18);
      await _lostNothing(it);
      return {'landed': took};
    }),
  ],
  // Six seconds each, from second 72 on. HLS has its sound apart, and only the
  // picture is missing there.
  for (final (film, part) in [
    (_hls, r'/v\d+/seg012\.'),
    (_dash, r'/chunk-stream\d-00013\.'),
  ])
    Check('E02 a part that is gone, $film', (it) async {
      await setHost({'errrate': '1', 'errstatus': '404', 'errpaths': part});
      await it.open(film, start: 60, budget: tenSeconds);
      await it.untilAt(60);
      await it.until('it is behind the hole', () => it.position > 82);
      await it.playsOn(5);
      expect((await it.asked()).map((it) => it.status), contains(404));
      expect(it.events.where(isAnEnd), isEmpty);
      // It leaves out what is gone. DASH lacks the sound as well, so mpv starts
      // its decoders anew behind that, and the next picture that stands by
      // itself is up to two seconds away.
      expect(it.leaps, everyElement(inInclusiveRange(0, 9)));
      return {'apart': await it.isInStep(), 'stood': it.stoodFor};
    }),
  // The app is judged by the same, with the same numbers: `live-hls-throttle` in
  // `tool/qoe/report.py`. A live DASH can't seek, so a change of its quality
  // begins with a later part, and that has to come first. It also needs an FFmpeg
  // that begins three parts before the end (ffmpeg-dash-live-start.patch): behind
  // the oldest part, the next ones are gone before it asks for them.
  for (final (kind, most) in [('hls-ladder', 3), ('dash-ladder', 8)])
    Check('E07 a line that gets too slow for a channel, $kind', minutes: 5, (
      it,
    ) async {
      // A channel never goes up, and the line was slow at the check before: a film
      // shows that it isn't any more.
      await it.open(_hls);
      await it.playsOn(5);
      await it.open(await it.channel(kind), isLive: true);
      await it.until('it plays', () => it.now.clock.playing);
      expect(it.now.isLive, isTrue);
      await waitFor(20000);
      final before = _lines(it);
      expect(before, greaterThan(480));
      it.forget();
      // Under what plays, and over what the next one down needs.
      await askTestServer('/_control/rate?kbps=${before > 720 ? 4000 : 2000}');
      final down = await it.until(
        'it goes down',
        () => _lines(it) < before,
        atMost: 60,
      );
      await waitFor(60000 - (down * 1000).round());
      expect(it.stoodFor, lessThan(most));
      expect(it.now.clock.playing, isTrue);
      expect(it.failures, isEmpty);
      // A change passes over up to 2.7 s of a channel in HLS, and in DASH over up
      // to two of its parts.
      expect(it.leaps, everyElement(inInclusiveRange(0, most)));
      return {
        'before': before,
        'after': _lines(it),
        'down': down,
        'stood': it.stoodFor,
        'apart': await it.isInStep(),
      };
    }),
];

int _lines(Trial it) =>
    it.track(TrackType.video, (it) => it.selected).height ?? 0;

const _hls = 'hls/master.m3u8';
const _dash = 'dash/manifest.mpd';
const _films = ['prog.mp4', _hls, _dash];

/// Has [film] play over a line, with a buffer of ten seconds.
Future<Line> _playsOver(Trial it, String film) async {
  final line = await Line.lay();
  await it.open('${line.address}/$film', start: 60, budget: tenSeconds);
  await it.untilAt(60);
  await it.playsOn(2);
  it.forget();
  return line;
}

Future<void> _lostNothing(Trial it) async {
  expect(it.leaps, isEmpty);
  expect(it.failures.where((it) => !it.recoverable), isEmpty);
  expect(it.events.whereType<Ended>(), isEmpty);
  await it.isInStep();
}
