// A film is asked for once, and pulled for as long as there is room. Many servers
// begin each answer slowly, and some count the questions.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/one_request_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';
import 'support/slow_start.dart';

/// Three minutes at 20 Mbit/s: a minute is 150 MB.
const _large = 'accept/prog_20m.mp4';
const _second = Duration(seconds: 1);
const _diagnostics = SkyPlayerDarwinDiagnostics();

/// Room for half a minute of it, so that a film is never there as a whole.
const _littleAhead = BufferBudget(
  maxBytes: 128 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 30),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 30),
  diskCacheBytes: 128 << 20,
);

/// Room for two minutes of it.
const _budget = BufferBudget(
  maxBytes: 512 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 120),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 60),
  diskCacheBytes: 256 << 20,
);

void main() {
  startDeviceTests();
  oneRequestRows();
}

/// [host]: the server's name, see [SlowStart.host].
void oneRequestRows({String host = '127.0.0.1'}) {
  Future<(SlowStart, Rig)> open(WidgetTester tester, String name) async {
    final server = await SlowStart.open(await Origin.start(name))
      ..host = host;
    final rig = Rig();
    await rig.show(tester);
    return (server, rig);
  }

  Future<void> play(Rig rig, Uri uri, {BufferBudget budget = _budget}) async {
    await rig.engine.open(
      RemoteSource(uri: uri, mediaType: MediaType.progressive),
      budget: budget,
    );
    await rig.playsOn(seconds: 1);
  }

  testWidgets('a server that is slow at first: a minute is there soon', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'ahead');
    await play(rig, server.film(_large));
    final watch = Stopwatch()..start();
    // On the simulator the engine decodes by itself, and holds less.
    final ahead = _second * (isSimulator ? 10 : 60);
    await rig.until(
      'so much is loaded',
      () => rig.now.buffered - rig.place > ahead,
      limit: _second * 15,
    );
    debugPrint('AHEAD: $ahead after ${watch.elapsed}, ${server.asked}');
    expect(server.longOnes, 1);
    // One for the end of the file, where some have their index.
    expect(server.asked, hasLength(lessThan(4)));
    // By these the app sees whether a server gives as much as the film needs.
    final stats = (await rig.engine.stats()).extra;
    expect(int.parse(stats['filmBitsPerSecond']!), closeTo(20e6, 4e6));
    expect(int.parse(stats['networkBytesPerSecond']!), greaterThan(100000));

    // Three presses of a key, right behind each other, within what is loaded:
    // each new line of this server is slow at first again.
    for (var press = 0; press < 3; press++) {
      watch.reset();
      await rig.seekAndLand(rig.place + _second * (isSimulator ? 3 : 10));
      debugPrint('PRESS $press after ${watch.elapsed}');
      expect(watch.elapsed, lessThan(_second * 2), reason: 'press $press');
    }
    expect(server.longOnes, 1);
  });

  // Its beginning and its end were asked for twice, and its index as well, one
  // after the other.
  testWidgets('a server that answers after eight seconds is asked once', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'thinks');
    server
      ..isSlowAtFirst = false
      ..thinks = _second * 8;
    final watch = Stopwatch()..start();
    await rig.engine.open(
      RemoteSource(
        uri: server.film('prog.mkv'),
        mediaType: MediaType.progressive,
      ),
      budget: _budget,
    );
    await rig.until('it plays', () => rig.plays, limit: _second * 60);
    debugPrint('THINKS: plays after ${watch.elapsed}, ${server.asked}');
    // Where AVPlayer shows it the film's index is needed first, and then its
    // beginning once more: three answers, one after the other.
    expect(watch.elapsed, lessThan(_second * (isSimulator ? 12 : 28)));
    expect(server.asked.where((it) => it.from == 0), hasLength(1));
    expect(server.asked.where((it) => it.from < 0), hasLength(1));
    expect(server.asked, hasLength(isSimulator ? 2 : 4));
  });

  // The film's end comes at once with both, so it could seem that they don't
  // answer a long request.
  testWidgets('a server that is slow with the beginning alone is asked once', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'slow-beginning');
    server.thinksAtTheBeginning = _second * 6;
    final watch = Stopwatch()..start();
    await play(rig, server.film('prog.mkv'));
    debugPrint('SLOW BEGINNING: plays after ${watch.elapsed}');
    // Given up, it would have thought for six seconds more.
    expect(watch.elapsed, lessThan(_second * 12));
    expect(server.asked.where((it) => it.from == 0), hasLength(1));
  });

  testWidgets('a server that is busy at first is asked for all of it again', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'busy');
    server
      ..refusesBeginnings = 1
      ..thinksAtTheBeginning = _second * 4;
    final watch = Stopwatch()..start();
    await play(rig, server.film('prog.mkv'));
    debugPrint('BUSY: plays after ${watch.elapsed}, ${server.asked}');
    expect(server.refused, 1);
    expect(
      server.asked.where((it) => it.from >= 0 && it.to != null),
      isEmpty,
      reason: 'it does take long requests',
    );
  });

  testWidgets('a jump takes one more, and the old one ends', (tester) async {
    final (server, rig) = await open(tester, 'jump');
    await play(rig, server.film(_large));
    await rig.seekAndLand(_second * 150);
    await rig.playsOn();
    expect(server.longOnes, 2);
    await rig.engine.stop();
    await Future<void>.delayed(_second * 2);
    final sent = server.sent;
    await Future<void>.delayed(_second * 3);
    expect(server.sent, sent, reason: 'nobody watches it any more');
  });

  for (final (what, limit) in [
    (LongOnes.cutOff, _second * 5),
    (LongOnes.ignored, _second * 15),
  ]) {
    testWidgets('where long ones are ${what.name}, it is asked for parts', (
      tester,
    ) async {
      final (server, rig) = await open(tester, 'parts');
      server.longOnesAre = what;
      final watch = Stopwatch()..start();
      await play(rig, server.film('prog.mkv'));
      debugPrint('PARTS ${what.name}: plays after ${watch.elapsed}');
      expect(watch.elapsed, lessThan(limit));
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      expect(server.longOnes, greaterThan(0));

      // Opened anew, it doesn't try again.
      final before = server.longOnes;
      await play(rig, server.film('prog.mkv'));
      expect(server.longOnes, before);
    });
  }

  // Its first bytes come by a request of their own. The one behind them has to
  // go on as far as it can, and nobody hears how the server takes that.
  for (final (what, limit) in [
    (LongOnes.served, _second * 5),
    (LongOnes.cutOff, _second * 10),
    (LongOnes.ignored, _second * 15),
  ]) {
    testWidgets('a server that makes up its ranges is found out, where long '
        'ones are ${what.name}', (tester) async {
      final (server, rig) = await open(tester, 'made-up');
      server
        ..longOnesAre = what
        ..piece = 4 << 20;
      await play(rig, server.film('prog.mp4'));
      final watch = Stopwatch()..start();
      await rig.engine.seekTo(_second * 500);
      await rig.until(
        'it is over',
        () => rig.failures.any((it) => !it.recoverable),
        limit: _second * 60,
      );
      debugPrint(
        'MADE UP in parts, ${what.name}: ${rig.now.route}, after '
        '${watch.elapsed}, at ${rig.place}, ${rig.failures.toList()}',
      );
      expect(rig.states, isNot(contains(PlaybackState.ended)));
      // Where it reads the film in one go the engine takes some eleven seconds to
      // see it.
      expect(watch.elapsed, lessThan(_second * 15));
      // The next mirror opens there.
      expect(rig.place, greaterThan(_second * 489));
    });

    testWidgets('the next film, begun while the last one plays, where long '
        'ones are ${what.name}', (tester) async {
      final (server, rig) = await open(tester, 'next');
      await play(rig, server.film('prog.mkv'));
      final film = server.film(_large);
      Iterable<({String path, int from, int? to})> ofIt() =>
          server.asked.where((it) => it.path == _large && it.from >= 0);
      await rig.engine.preload(
        RemoteSource(uri: film, mediaType: MediaType.progressive),
        budget: _budget,
      );
      await rig.until('it is begun', () => ofIt().isNotEmpty);
      await Future<void>.delayed(_second * 6);
      expect(ofIt().map((it) => it.from), [0]);

      server.longOnesAre = what;
      final watch = Stopwatch()..start();
      await play(rig, film);
      await rig.playsOn(seconds: 9, limit: limit + _second * 10);
      debugPrint(
        'NEXT ${what.name}: ten seconds after ${watch.elapsed}, ${ofIt()}',
      );
      expect(watch.elapsed, lessThan(limit + _second * 10));
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      final behind = ofIt().skip(1).toList();
      expect(behind.first.from, greaterThan(4 << 20));
      expect(behind.first.to, isNull);
      if (what == LongOnes.served) {
        expect(behind, hasLength(1));
      } else {
        expect(behind.last.to, isNotNull);
      }
    });
  }

  // They are up to a hundred megabytes, and the engine would read them first.
  testWidgets('the fonts of a film come behind its first picture', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'fonts');
    await play(rig, server.film('formats/fonts.mkv'));
    bool isForFonts(({String path, int from, int? to}) it) =>
        it.from > 0 && it.to != null;
    expect(server.asked.where(isForFonts), isEmpty);
    final text = rig.engine.tracks.firstWhere(
      (it) => it.ref.type == TrackType.text,
    );
    await rig.engine.selectTrack(text.ref);
    await rig.until(
      'they are asked for',
      () => server.asked.any(isForFonts),
      limit: _second * 25,
    );
    await waitUntil(
      'a line is drawn',
      () async => (await _diagnostics.drawnSubtitles()).isNotEmpty,
    );
    expect(server.asked.where(isForFonts), hasLength(1));
    expect(rig.failures, isEmpty);
  });

  // Many a server takes one connection at a time, and that is the film's.
  testWidgets('fonts that are refused are asked for again', (tester) async {
    final (server, rig) = await open(tester, 'later');
    // Each time the film's first bytes come first: they say where the fonts are.
    int questions() =>
        server.asked.where((it) => it.from == 0 && it.to != null).length;
    await play(rig, server.film('formats/fonts.mkv'));
    final before = questions();
    final long = server.longOnes;
    server.refusesParts = true;
    final text = rig.engine.tracks.firstWhere(
      (it) => it.ref.type == TrackType.text,
    );
    await rig.engine.selectTrack(text.ref);
    await rig.until(
      'they are refused',
      () => questions() > before && server.refused > 0,
      limit: _second * 25,
    );
    server.refusesParts = false;
    final watch = Stopwatch()..start();
    // The film has half a minute, and that may be over before they come.
    await rig.engine.pause();
    await rig.until(
      'they are asked for again',
      () => server.asked.any((it) => it.from > 0 && it.to != null),
      limit: _second * 90,
    );
    expect(questions(), greaterThanOrEqualTo(before + 2));
    debugPrint('FONTS asked for again after ${watch.elapsed}');
    await waitUntil(
      'a line is drawn',
      () async => (await _diagnostics.drawnSubtitles()).isNotEmpty,
    );
    expect(server.longOnes, long, reason: 'the film has kept its line');
    await rig.engine.play();
    await rig.playsOn(seconds: 1);
    expect(rig.failures, isEmpty);
  });

  // Behind a pause or a sleep the line may be dead, and nobody says so. What is
  // loaded plays, and the rest is asked for anew in that time.
  // The two things that a change of the network does to a line. The next request
  // goes by whatever network there is then.
  for (final (name, breaks) in [
    ('is cut', (SlowStart server) => server.cut()),
    ('falls silent', (SlowStart server) => server.hush()),
  ]) {
    testWidgets('a line that $name while it plays', (tester) async {
      final (server, rig) = await open(tester, 'line');
      await play(rig, server.film(_large), budget: _littleAhead);
      await rig.until(
        'it has loaded ahead',
        () => rig.now.buffered > rig.place + _second * 24,
      );
      final before = rig.heard.length;
      final asked = server.longOnes;
      final watch = Stopwatch()..start();
      breaks(server);
      await rig.until(
        'it asks anew',
        () => server.longOnes > asked,
        limit: _second * 40,
      );
      debugPrint('LINE $name: asked anew after ${watch.elapsed}');
      await rig.playsOn(seconds: 30, limit: _second * 40);
      expect(rig.since(before).toSet(), {PlaybackState.ready});
      expect(rig.failures, isEmpty);
      expect(server.longOnes, asked + 1);
      // From where the last one had got to, and not from the picture.
      expect(server.asked.last.from, greaterThan(24 * 2 << 20));
    });
  }

  testWidgets('a line that has died in a pause', (tester) async {
    final (server, rig) = await open(tester, 'hush');
    await play(rig, server.film(_large), budget: _littleAhead);
    await rig.until(
      'it has loaded ahead',
      () => rig.now.buffered > rig.place + _second * 24,
    );
    await rig.engine.pause();
    server.hush();
    await Future<void>.delayed(_second * 3);
    await rig.engine.play();
    await rig.playsOn(seconds: 1);
    final before = rig.heard.length;
    await rig.playsOn(seconds: 45, limit: _second * 60);
    expect(rig.since(before).toSet(), {PlaybackState.ready});
    expect(rig.failures, isEmpty);
    expect(server.longOnes, 2);
  });

  // Some servers say 403 for a while to a line that has asked too often. The
  // software route, which the simulator takes, can't begin again by itself.
  if (isSimulator) return;

  testWidgets('refused for a moment while it plays, nobody notices', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'refused');
    await play(rig, server.film(_large), budget: _littleAhead);
    await rig.until(
      'it has loaded ahead',
      () => rig.now.buffered > rig.place + _second * 24,
    );
    final before = rig.heard.length;
    server.refuse(_second * 8);
    await rig.playsOn(seconds: 40, limit: _second * 60);
    debugPrint('REFUSED ${server.refused} times');
    expect(server.refused, greaterThan(1));
    expect(rig.since(before).toSet(), {PlaybackState.ready});
    // Only the app hears of it, and looks for a new link.
    expect(rig.failures.map((it) => it.kind).toSet(), {FailureKind.expired});
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
  });

  testWidgets('refused twice, the app hears of both at once', (tester) async {
    final (server, rig) = await open(tester, 'twice');
    await play(rig, server.film(_large), budget: _littleAhead);
    for (var time = 1; time <= 2; time++) {
      await rig.until(
        'it has loaded ahead',
        () => rig.now.buffered > rig.place + _second * 24,
        limit: _second * 60,
      );
      final (told, before) = (rig.failures.length, server.refused);
      server.refuse(_second * 3);
      await rig.until(
        'it is refused',
        () => server.refused > before,
        limit: _second * 60,
      );
      final watch = Stopwatch()..start();
      await rig.until('the app hears of it', () => rig.failures.length > told);
      debugPrint('REFUSED time $time: told after ${watch.elapsed}');
      expect(rig.failures.last.kind, FailureKind.expired);
      expect(rig.failures.last.recoverable, isTrue);
      expect(watch.elapsed, lessThan(_second));
      // What is loaded plays on, and says nothing about the server.
      final sent = server.sent;
      await rig.until(
        'it is let in again',
        () => server.sent > sent + (8 << 20),
        limit: _second * 40,
      );
      await rig.playsOn(seconds: 5, limit: _second * 40);
    }
  });

  testWidgets('refused for a moment behind a jump, it goes on there', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'jumped');
    await play(rig, server.film(_large), budget: _littleAhead);
    server.refuse(_second * 4);
    final watch = Stopwatch()..start();
    await rig.engine.seekTo(_second * 120);
    await rig.playsOn(seconds: 2);
    debugPrint('REFUSED ${server.refused} times, on after ${watch.elapsed}');
    expect(rig.place, closeToTime(_second * 122, _second * 2));
    expect(server.refused, greaterThan(1));
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
    // The app leaves the source to the engine as long as it hears this.
    expect(rig.failures.map((it) => it.kind).toSet(), {FailureKind.expired});
  });

  testWidgets('refused for longer behind a jump, one byte is asked for', (
    tester,
  ) async {
    final (server, rig) = await open(tester, 'door');
    await play(rig, server.film(_large), budget: _littleAhead);
    // Between two of the moments at which it is asked, some 20 and 25 seconds
    // behind the jump. From then on ten seconds lie between them.
    server.refuse(_second * 22);
    final watch = Stopwatch()..start();
    await rig.engine.seekTo(_second * 120);
    await rig.playsOn(seconds: 2, limit: _second * 60);
    debugPrint('REFUSED ${server.refused} times, on after ${watch.elapsed}');
    expect(watch.elapsed, lessThan(_second * 40));
    expect(server.refused, lessThan(16));
    expect(rig.place, closeToTime(_second * 122, _second * 2));
    expect(rig.failures.map((it) => it.kind).toSet(), {FailureKind.expired});
    expect(rig.failures.where((it) => !it.recoverable), isEmpty);
  });
}
