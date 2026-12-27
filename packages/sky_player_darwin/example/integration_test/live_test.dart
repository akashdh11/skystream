// Channels: the live edge and the way back, a pause, and everything that a server
// or an encoder can do wrong. A channel that comes back is played on without
// anybody's help (A04).
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/live_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
// The last test breaks the channel for ten minutes. `SOAK_MINUTES` says for how
// long, and `SOAK_SEED` repeats a round that has failed.
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/channel.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);
const _soak = Duration(
  minutes: int.fromEnvironment('SOAK_MINUTES', defaultValue: 10),
);

extension on Rig {
  /// A channel never has a length, and says where one can go in it.
  void expectAChannel() {
    expect(now.isLive, isTrue);
    expect(now.isSeekable, isTrue);
    expect(now.duration, Duration.zero);
    expect(now.seekableStart, lessThanOrEqualTo(now.seekableEnd!));
    // Of the same moment: until the next snapshot only the place goes on.
    expect(now.seekableEnd, greaterThanOrEqualTo(now.clock.anchor - _second));
  }

  Iterable<Failed> get last => failures.where((it) => !it.recoverable);

  /// The longest time since [from] in which it stood though it should play.
  Duration standing(int from) {
    var (longest, since) = (Duration.zero, null as Duration?);
    for (final (:at, :playing, place: _) in _marks.skip(from)) {
      if (playing) {
        if (since != null && at - since > longest) longest = at - since;
        since = null;
      } else {
        since ??= at;
      }
    }
    return longest;
  }

  /// How far each snapshot since [from] was ahead of where the one before it
  /// could have played to.
  List<Duration> leaps(int from) {
    final marks = _marks.skip(from).toList();
    return [
      for (var i = 1; i < marks.length; i++)
        if (marks[i].place -
                marks[i - 1].place -
                (marks[i].at - marks[i - 1].at)
            case final leap when leap > _second * 2)
          leap,
    ];
  }

  /// How far each snapshot since [from] was behind the one before it.
  List<Duration> stepsBack(int from) {
    final places = [for (final it in _marks.skip(from)) it.place];
    return [
      for (var i = 1; i < places.length; i++)
        // The clock that goes on between two snapshots is a guess.
        if (places[i - 1] - places[i] case final step when step > _second ~/ 4)
          step,
    ];
  }
}

/// When each snapshot came, whether it played, and its place.
final _marks = <({Duration at, bool playing, Duration place})>[];

void main() {
  startDeviceTests();

  Future<(Channel, Rig)> tuneIn(
    WidgetTester tester,
    String name, {
    int length = 5,
    bool dates = true,
    bool isEvent = false,
    bool sound = false,
    Duration? behind,
    Map<String, String> headers = const {},
  }) async {
    final origin = await Origin.start(name);
    final channel = await Channel.open(
      origin.media,
      requires: headers,
      length: length,
      dates: dates,
      isEvent: isEvent,
    );
    addTearDown(channel.close);
    final rig = Rig();
    _marks.clear();
    final clock = Stopwatch()..start();
    rig.engine.snapshots.listen(
      (it) => _marks.add((
        at: clock.elapsed,
        playing: rig.plays,
        place: it.clock.now,
      )),
    );
    await rig.show(tester);
    await rig.engine.open(
      RemoteSource(
        uri: sound ? channel.radio : channel.uri,
        mediaType: MediaType.hls,
        isLiveHint: true,
        headers: headers,
      ),
      budget: deviceBudget,
      liveTargetOffset: behind,
    );
    await rig.playsOn(seconds: 2);
    return (channel, rig);
  }

  testWidgets('it begins at the live edge', (tester) async {
    final (_, rig) = await tuneIn(tester, 'edge');
    expect(rig.now.route, 'aether.bypass');
    rig.expectAChannel();
    expect(rig.now.atLiveEdge, isTrue);
    expect(rig.now.liveOffset, lessThanOrEqualTo(_second * 10));
    expect(rig.now.videoHeight, 480);
  });

  testWidgets('back, and to the edge again', (tester) async {
    final (_, rig) = await tuneIn(tester, 'back', length: 20);
    final edge = rig.place;
    final heard = rig.snapshots.length;
    await rig.seekAndLand(edge - _second * 40);
    final during = rig.snapshots.skip(heard).toList();
    expect(during.first.state, PlaybackState.buffering);
    expect(during.first.liveOffset, greaterThan(_second * 30));
    // Place and distance belong together: the edge they mean stays the same,
    // or goes on by a part or two.
    for (final it in during) {
      final itsEdge = it.clock.anchor + it.liveOffset!;
      expect(itsEdge, closeToTime(edge, _second * 15));
    }
    await rig.playsOn(seconds: 2);
    expect(rig.now.atLiveEdge, isFalse);
    expect(rig.now.liveOffset, greaterThan(_second * 30));
    final before = rig.heard.length;
    await rig.engine.seekToLiveEdge();
    await rig.until('it is live again', () => rig.now.atLiveEdge && rig.plays);
    expect(rig.place, greaterThanOrEqualTo(edge - _second));
    expect(rig.since(before), isNot(contains(PlaybackState.opening)));
    await rig.playsOn(seconds: 3);
    expect(rig.failures, isEmpty);
  });

  testWidgets('a place outside of the window is the nearest one', (
    tester,
  ) async {
    final (_, rig) = await tuneIn(tester, 'outside', length: 10);
    // The zero is another place than the oldest one only then.
    await rig.until(
      'the window has moved on',
      () => rig.now.seekableStart! > Duration.zero,
    );
    await rig.engine.seekTo(Duration.zero);
    await rig.until('it is further back', () => !rig.now.atLiveEdge);
    await rig.playsOn(seconds: 2);
    expect(rig.place, closeToTime(rig.now.seekableStart!, _second * 8));
    expect(rig.now.liveOffset, greaterThan(_second * 20));
    await rig.engine.seekTo(const Duration(hours: 1));
    await rig.until('it is live', () => rig.now.atLiveEdge && rig.plays);
    await rig.playsOn(seconds: 2);
    expect(rig.place, closeToTime(rig.now.seekableEnd!, _second * 8));
    rig.expectAChannel();
    expect(rig.last, isEmpty);
  });

  testWidgets('a pause that is longer than the window', (tester) async {
    final (_, rig) = await tuneIn(tester, 'pause');
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused);
    final at = rig.place;
    await Future<void>.delayed(_second * 50);
    expect(rig.now.state, PlaybackState.ready);
    expect(rig.place, closeToTime(at, _second));
    expect(rig.now.atLiveEdge, isFalse, reason: 'the channel went on');
    await rig.engine.play();
    await rig.playsOn(seconds: 5, limit: _second * 10);
    await rig.engine.seekToLiveEdge();
    await rig.until('it is live again', () => rig.now.atLiveEdge && rig.plays);
    await rig.playsOn(seconds: 5);
    expect(rig.failures, isEmpty);
  });

  testWidgets('a wished distance to the edge', (tester) async {
    const wish = Duration(seconds: 45);
    final (channel, rig) = await tuneIn(
      tester,
      'distance',
      length: 15,
      behind: wish,
    );
    // Where it began: without a wish that is three segments behind the end.
    final first = channel.asked
        .map((it) => it.path.split('/'))
        .where((it) => it.first == 'v480')
        .map((it) => int.parse(it[1]))
        .reduce(min);
    expect(
      Channel.segment * (channel.length - first),
      closeToTime(wish, Channel.segment),
    );
    await rig.playsOn(seconds: 10);
    rig.expectAChannel();
    expect(rig.last, isEmpty);
  });

  // AVPlayer gives it to every host that it is sent on to. So it may not have the
  // address before somebody has looked where that leads.
  testWidgets('a secret stays with the host that it is for', (tester) async {
    final origin = await Origin.start('secret');
    final channel = await Channel.open(origin.media);
    addTearDown(channel.close);
    final door = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => door.close(force: true));
    var heardIt = false;
    door.listen((it) {
      heardIt |= it.headers['authorization'] != null;
      it.response
        ..statusCode = HttpStatus.found
        ..headers.set('location', '${channel.uri}');
      it.response.close();
    });
    // For longer than a look may take.
    channel.isSilent(_second * 8);
    final rig = Rig();
    await rig.show(tester);
    await rig.open(
      RemoteSource(
        uri: Uri.http('127.0.0.1:${door.port}', '/channel.m3u8'),
        mediaType: MediaType.hls,
        isLiveHint: true,
        headers: const {'Authorization': 'made-up'},
      ),
    );
    await rig.playsOn(seconds: 5, limit: _second * 40);
    expect(heardIt, isTrue);
    expect(channel.asked.where((it) => it.hasAuthorization), isEmpty);
    expect(rig.last, isEmpty);
  });

  testWidgets('sound alone', (tester) async {
    final (channel, rig) = await tuneIn(tester, 'radio', sound: true);
    rig.expectAChannel();
    final from = rig.place;
    channel.startsAnew();
    await rig.until(
      'it has played 40 s',
      () => rig.plays && rig.place >= from + _second * 40,
      limit: _second * 60,
    );
    expect(rig.last, isEmpty);
  });

  // AVPlayer doesn't read HEVC out of a transport stream, so here the engine does.
  testWidgets('HEVC in a transport stream', (tester) async {
    final origin = await Origin.start('hevcts');
    final channel = await origin.broadcast(
      'hls-hevc',
      playlist: 'index.m3u8',
      parts: '#EXTINF',
      secs: 150,
    );
    final rig = Rig();
    await rig.show(tester);
    final clock = Stopwatch()..start();
    await rig.open(
      RemoteSource(uri: channel, mediaType: MediaType.hls, isLiveHint: true),
    );
    await rig.until('it plays', () => rig.plays);
    final after = clock.elapsed;
    await rig.playsOn(seconds: 20);
    debugPrint(
      'LIVE hevc in ts: ${rig.now.route} after ${after.inMilliseconds} ms, '
      '${rig.now.seekableStart} to ${rig.now.seekableEnd} at ${rig.place}',
    );
    expect(rig.now.route, anyOf('aether.loopback', 'aether.software'));
    expect(rig.now.isLive, isTrue);
    expect(rig.now.videoHeight, isNotNull);
    await rig.seekAndLand(rig.place - _second * 10);
    await rig.playsOn(seconds: 3);
    await origin.tell('drop', {'secs': 8});
    await Future<void>.delayed(_second * 20);
    await rig.playsOn(seconds: 5);
    expect(rig.last, isEmpty);
    // The engine can't open such a channel anew at its place. So a setting waits
    // for the next time.
    await rig.engine.setDelays(audio: const Duration(milliseconds: 100));
    await rig.playsOn(seconds: 5);
    expect(rig.last, isEmpty);
    if (!Platform.isIOS || !const bool.fromEnvironment('HOST')) return;
    // Behind another app for longer than the engine holds on to the film.
    // The simulator's decoder writes there too, and ends no line.
    // ignore: avoid_print
    print('\nHOST leave');
    await rig.until('nobody sees it', () => rig.now.paused);
    await Future<void>.delayed(_second * 20);
    // ignore: avoid_print
    print('\nHOST back');
    await Future<void>.delayed(_second * 2);
    await rig.engine.play();
    await rig.playsOn(seconds: 5);
    expect(rig.last, isEmpty);
  });

  // For this one the engine has no way of its own.
  testWidgets('MPEG-2 without a master', (tester) async {
    final origin = await Origin.start('mpeg2');
    final channel = await Channel.open(
      origin.media,
      picture: 'formats/mpeg2_ts',
      parts: 10,
    );
    addTearDown(channel.close);
    final rig = Rig();
    await rig.show(tester);
    final clock = Stopwatch()..start();
    await rig.open(
      RemoteSource(
        uri: channel.picture,
        mediaType: MediaType.hls,
        isLiveHint: true,
      ),
    );
    await rig.until('it plays', () => rig.plays);
    final after = clock.elapsed;
    expect(rig.now.videoHeight, 720);
    await rig.playsOn(seconds: 20);
    debugPrint(
      'LIVE MPEG-2: ${rig.now.route} after ${after.inMilliseconds} ms, '
      'told ${rig.failures.toList()}',
    );
    expect(rig.now.isLive, isTrue);
    expect(rig.last, isEmpty);
  });

  group('It plays on by itself after', () {
    /// [away] is how long the fault lasts, and [mayStand] how long nothing may
    /// move, both in seconds.
    void after(
      String name,
      void Function(Channel) breakIt, {
      required int mayStand,
      int away = 0,
      bool isOpenedAnew = false,
    }) => testWidgets(name, (tester) async {
      final (channel, rig) = await tuneIn(tester, 'fault');
      final (from, heard) = (_marks.length, rig.heard.length);
      await rig.playsOn(seconds: 6);
      breakIt(channel);
      // What it had loaded before has played out by then.
      await Future<void>.delayed(_second * (away + 40));
      await rig.playsOn(seconds: 10, limit: _second * 20);
      final (stood, back) = (rig.standing(from), rig.stepsBack(from));
      debugPrint(
        'LIVE $name: stood for ${stood.inMilliseconds} ms, '
        'back by $back, failures: ${rig.failures.toList()}',
      );
      expect(rig.last, isEmpty);
      if (isOpenedAnew) expect(rig.failures, isNotEmpty);
      expect(stood, lessThanOrEqualTo(_second * mayStand));
      expect(back, isEmpty);
      expect(rig.since(heard), isNot(contains(PlaybackState.opening)));
      rig.expectAChannel();
    });

    after('an encoder that stands', away: 15, mayStand: 15, (it) {
      it.stops(_second * 15);
    });
    after(
      'an encoder that stands for long',
      away: 45,
      mayStand: 45,
      isOpenedAnew: true,
      (it) {
        it.stops(_second * 45);
      },
    );
    after('a server that says nothing', away: 35, mayStand: 40, (it) {
      it.isSilent(_second * 35);
    });
    after('a server that is gone', away: 35, mayStand: 45, (it) {
      it.isGone(_second * 35);
    });
    after('a server that comes back slowly', away: 45, mayStand: 50, (it) {
      it
        ..isGone(_second * 30)
        ..isSlow(_second * 4, _second * 60);
    });
    after('playlists that it refuses', away: 20, mayStand: 15, (it) {
      it.refuses(404, _second * 20);
    });
    // Behind a 410 AVPlayer gives the newest segment an older one's place: its
    // picture goes on, and its clock goes back by one segment or by several.
    after('playlists that are gone', away: 16, mayStand: 15, (it) {
      it.refuses(410, _second * 16);
    });
    // AVPlayer goes on by itself, its clock back by several segments, or it gives
    // up and the channel is opened again.
    after('segments that it refuses', away: 40, mayStand: 30, (it) {
      it.refuses(404, _second * 40, what: 'v480/');
    });
    after('a server that is overloaded', away: 40, mayStand: 45, (it) {
      it.refuses(503, _second * 40);
    });
    after('an encoder that begins anew', mayStand: 5, (it) {
      it.startsAnew();
    });
    after('segments that were left out', mayStand: 20, (it) {
      it.skips(12);
    });
    after('something else in between', mayStand: 5, (it) {
      it.breaks();
    });
  });

  // Nothing has a date here, so only the numbers of its playlist say that nothing
  // new has come. Whoever goes by the time that has passed takes the last parts
  // for new ones and shows them once more: its place leaps ahead then.
  for (final (time, isLong) in [(20, false), (45, true)]) {
    testWidgets('behind $time s of nothing new it goes on where it stood', (
      tester,
    ) async {
      final (channel, rig) = await tuneIn(tester, 'stood', dates: false);
      final from = _marks.length;
      await rig.playsOn(seconds: 6);
      channel.stops(_second * time);
      await Future<void>.delayed(_second * (time + 40));
      await rig.playsOn(seconds: 10, limit: _second * 20);
      final (leaps, back) = (rig.leaps(from), rig.stepsBack(from));
      debugPrint(
        'LIVE stood $time s: for ${rig.standing(from)}, ahead by $leaps, back '
        'by $back, failures: ${rig.failures.toList()}',
      );
      expect(leaps, isEmpty);
      expect(back, isEmpty);
      expect(rig.last, isEmpty);
      expect(rig.failures, isLong ? isNotEmpty : isEmpty);
      rig.expectAChannel();
    });
  }

  testWidgets('a server that stays away is given up', (tester) async {
    final (channel, rig) = await tuneIn(tester, 'away');
    await channel.close();
    await rig.untilFailed(limit: _second * 120);
    expect(rig.failures.map((it) => it.recoverable), [true, false]);
    expect(rig.last.single.kind, FailureKind.network);
    expect(rig.stepsBack(0), isEmpty);
  });

  testWidgets('an event keeps its beginning, and ends', (tester) async {
    final (channel, rig) = await tuneIn(tester, 'event', isEvent: true);
    await rig.playsOn(seconds: 15);
    rig.expectAChannel();
    expect(rig.now.seekableStart, Duration.zero);
    await rig.seekAndLand(_second);
    await rig.playsOn(seconds: 2);
    channel.ends();
    await rig.until(
      'it has ended',
      () => rig.now.state == PlaybackState.ended,
      limit: _second * 90,
    );
    expect(rig.failures, isEmpty);
  });

  testWidgets('a channel that is over ends', (tester) async {
    final (channel, rig) = await tuneIn(tester, 'over');
    channel.ends();
    await rig.until(
      'it has ended',
      () => rig.now.state == PlaybackState.ended,
      limit: _second * 60,
    );
    expect(rig.failures, isEmpty);
  });

  testWidgets('a link that has run out gets a minute', (tester) async {
    final (channel, rig) = await tuneIn(tester, 'expired');
    channel.refuses(403, const Duration(hours: 1));
    await rig.until(
      'it is told',
      () => rig.failures.isNotEmpty,
      limit: _second * 60,
    );
    expect(rig.failures.first.recoverable, isTrue);
    final watch = Stopwatch()..start();
    await rig.untilFailed(limit: _second * 100);
    expect(watch.elapsed, greaterThan(_second * 50));
    expect(rig.last.single.kind, FailureKind.expired);
    expect(rig.last.single.httpStatus, 403);
  });

  testWidgets(
    'A04: ${_soak.inMinutes} minutes of a channel that keeps breaking',
    (tester) async {
      final seed = const int.fromEnvironment('SOAK_SEED') == 0
          ? Random().nextInt(1 << 30) + 1
          : const int.fromEnvironment('SOAK_SEED');
      debugPrint('LIVE soak: --dart-define=SOAK_SEED=$seed');
      final random = Random(seed);
      final (channel, rig) = await tuneIn(
        tester,
        'soak',
        // It refuses every request that comes without them.
        headers: const {
          'Cookie': 'own=made-up-1',
          'Referer': 'http://made-up-2.test/',
        },
      );
      final clock = Stopwatch()..start();
      while (clock.elapsed < _soak) {
        final time = _second * (4 + random.nextInt(27));
        final status = [404, 500, 502, 503][random.nextInt(4)];
        final (what, fault) = <(String, void Function())>[
          ('stops for $time', () => channel.stops(time)),
          ('says nothing for $time', () => channel.isSilent(time)),
          ('is gone for $time', () => channel.isGone(time)),
          ('says $status for $time', () => channel.refuses(status, time)),
          ('begins anew', () => channel.startsAnew(part: random.nextInt(100))),
          ('breaks', channel.breaks),
          ('leaves some out', () => channel.skips(1 + random.nextInt(20))),
        ][random.nextInt(7)];
        final from = _marks.length;
        debugPrint('LIVE soak ${clock.elapsed}: it $what');
        fault();
        await Future<void>.delayed(time + _second * (30 + random.nextInt(20)));
        await rig.playsOn(seconds: 3, limit: _second * 40);
        final back = rig.stepsBack(from);
        debugPrint(
          'LIVE soak: stood for ${rig.standing(from)}, back by $back, '
          'on ${rig.now.route}',
        );
        expect(rig.last, isEmpty, reason: 'after it $what');
        expect(back, isEmpty, reason: 'after it $what');
      }
      for (final kind in ['.m3u8', '.ts']) {
        final asked = channel.asked.where((it) => it.path.endsWith(kind));
        debugPrint('LIVE soak: ${asked.length} times it asked for a $kind');
        expect(asked, isNotEmpty, reason: kind);
        expect(asked.where((it) => it.lacks.isNotEmpty), isEmpty, reason: kind);
      }
    },
    timeout: Timeout(_soak * 2 + const Duration(minutes: 5)),
  );
}
