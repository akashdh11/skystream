// What the system does to a film: the app leaves the screen, somebody calls, a
// button is pressed on the lock screen. Each story on AetherEngine and on mpv.
//
// The app stays where it is: the tests say UIKit's words themselves, and press
// right behind the system's buttons. What only a person with an iPhone can do
// is on the plan's list.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/system_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();

Future<void> _wait(int seconds) =>
    Future<void>.delayed(Duration(seconds: seconds));

extension on Rig {
  List<RemoteCommand> get commands => [...heard.whereType<RemoteCommand>()];

  /// Presses, and waits until Dart has heard of it.
  Future<void> press(String name, {double? by}) async {
    final before = commands.length;
    await _diagnostics.press(name, by: by);
    await until('$name is told', () => commands.length > before);
  }
}

void main() {
  startDeviceTests();

  tearDown(() async {
    await _diagnostics.comeBack();
    await _diagnostics.sendAllToMpv(false);
  });

  // ---- while the app is busy

  // A report counts from the moment it goes out. AetherEngine tells its place
  // over the main thread, mpv says that of its last picture, and a clock that
  // has only just started stands for a moment.
  for (final (path, type, route) in [
    ('hls/master.m3u8', MediaType.hls, 'aether.bypass'),
    (
      'prog.mkv',
      MediaType.progressive,
      isSimulator ? 'aether.software' : 'aether.loopback',
    ),
    ('dash/manifest.mpd', MediaType.dash, 'mpv'),
  ]) {
    testWidgets('$path: each report has the right place', (tester) async {
      final origin = await Origin.start('busy');
      final rig = Rig();
      await rig.show(tester);

      /// While it plays on through [work], all reports say the same.
      Future<void> agree(
        String when,
        int reports,
        Future<void> Function() work,
      ) async {
        await rig.until('it plays', () => rig.plays);
        await _wait(1);
        final before = rig.snapshots.length;
        await work();
        // Where the film would have begun, by each of them.
        final begins = [
          for (final PlayerSnapshot(:clock) in rig.snapshots.skip(before))
            if (clock.playing)
              clock.anchor.inMilliseconds - clock.anchorMicros ~/ 1000,
        ]..sort();
        final late = [for (final it in begins) begins.last - it];
        debugPrint('SYSTEM $route: $when, behind the best by $late ms');
        expect(begins.length, greaterThanOrEqualTo(reports));
        // A machine with too much to do may stop us for a moment between the
        // place and its report: once, and not for as long as the faults that
        // this looks for. They were 0.25 s and more, or in several reports.
        expect(late.first, lessThan(200), reason: '$when: $late');
        expect(late[1], lessThan(100), reason: '$when: $late');
      }

      await rig.open(RemoteSource(uri: origin.media(path), mediaType: type));
      await agree('behind the start', 3, () => rig.playsOn(seconds: 4));
      await rig.seekAndLand(const Duration(seconds: 90));
      await agree('behind a seek', 3, () => rig.playsOn(seconds: 4));
      await agree('behind busy moments', 7, () async {
        for (var i = 0; i < 8; i++) {
          // A report goes out each second. So it falls into some of them.
          await Future<void>.delayed(Duration(milliseconds: 1130 + 110 * i));
          sleep(const Duration(milliseconds: 700));
        }
        await rig.playsOn();
      });
      expect(rig.now.route, route);
    });
  }

  // ---- while the app is away: a phone and a tablet only

  void onEach(
    String what,
    Future<void> Function(Rig rig, Origin origin) story, {
    bool onlyOnIos = false,
    bool onlyOnMac = false,
    bool opens = true,
    Duration limit = const Duration(minutes: 2),
  }) {
    for (final engine in ['aether', 'mpv']) {
      testWidgets(
        '$engine: $what',
        (tester) async {
          final origin = await Origin.start('sys$engine');
          await _diagnostics.sendAllToMpv(engine == 'mpv');
          final rig = Rig();
          await rig.show(tester);
          if (opens) {
            await rig.open(origin.film('prog.mkv'));
            await rig.playsOn(seconds: 2);
            expect(rig.now.route.startsWith(engine), isTrue);
          }
          await story(rig, origin);
        },
        skip: onlyOnIos && !Platform.isIOS || onlyOnMac && !Platform.isMacOS,
        timeout: Timeout(limit),
      );
    }
  }

  onEach('stands while the app is away, and plays on at its return', (
    rig,
    _,
  ) async {
    await _diagnostics.goAway();
    await rig.until('it stands', () => rig.now.paused);
    final place = rig.place;
    await rig.staysPaused(place);
    await _diagnostics.watchPictures();
    await _diagnostics.comeBack();
    await rig.playsOn();
    expect(rig.place, greaterThanOrEqualTo(place));
    expect((await _diagnostics.pictures())!.picture, isTrue);
    expect(rig.failures, isEmpty);
  }, onlyOnIos: true);

  onEach('a Mac that falls asleep pauses it, and it stays paused', (
    rig,
    _,
  ) async {
    await _diagnostics.fallAsleep();
    await rig.until('it stands', () => rig.now.paused);
    final place = rig.place;
    await _wait(2);
    await _diagnostics.wake();
    await rig.staysPaused(place);
    await rig.engine.play();
    await rig.playsOn();
    expect(rig.place, greaterThanOrEqualTo(place));
    expect(rig.failures, isEmpty);
  }, onlyOnMac: true);

  onEach('plays on behind another app where it may', (rig, _) async {
    await rig.engine.setBackgroundPlayback(true);
    await _diagnostics.goAway();
    await rig.playsOn(seconds: 3);
    expect(rig.now.paused, isFalse);
    await _diagnostics.comeBack();
    await rig.playsOn(seconds: 2);
    expect(rig.failures, isEmpty);
  }, onlyOnIos: true);

  // AetherEngine lets go of a film that stands behind another app for 15 s.
  onEach('is where it was after a long time away', (rig, _) async {
    final length = rig.now.duration;
    await _diagnostics.goAway();
    await rig.until('it stands', () => rig.now.paused);
    final place = rig.place;
    await _wait(20);
    expect(rig.now.duration, length);
    expect(rig.place, closeToTime(place, const Duration(milliseconds: 300)));
    await _diagnostics.comeBack();
    await rig.playsOn();
    expect(rig.place, greaterThanOrEqualTo(place));
    expect(rig.place, lessThan(place + const Duration(seconds: 10)));
    expect(rig.failures, isEmpty);
  }, onlyOnIos: true);

  // Opened anew, such a film could only begin again.
  onEach(
    'so is one whose server sends it only from its start',
    (rig, origin) async {
      await origin.tell('host', {'norange': 1});
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn(seconds: 4);
      expect(rig.now.isSeekable, isFalse);
      await _diagnostics.goAway();
      await rig.until('it stands', () => rig.now.paused);
      final place = rig.place;
      await _wait(20);
      await _diagnostics.comeBack();
      await rig.playsOn(seconds: 2);
      expect(rig.place, greaterThanOrEqualTo(place));
      expect(rig.failures, isEmpty);
    },
    onlyOnIos: true,
    opens: false,
  );

  onEach('shows its picture after a long pause away, and stays paused', (
    rig,
    _,
  ) async {
    await rig.engine.pause();
    await rig.until('it stands', () => rig.now.paused);
    final place = rig.place;
    await _diagnostics.goAway();
    await _wait(20);
    await _diagnostics.comeBack();
    await rig.until('it is ready', () => rig.isReady);
    await _diagnostics.watchPictures();
    await rig.staysPaused(place);
    expect((await _diagnostics.pictures())!.picture, isTrue);
    await rig.engine.play();
    await rig.playsOn();
  }, onlyOnIos: true);

  onEach(
    'opened while the app is away, it waits for the return',
    (rig, origin) async {
      await _diagnostics.goAway();
      await rig.open(origin.film('prog.mkv'));
      await rig.until('it is loaded', () => rig.isReady);
      await rig.staysPaused(rig.place);
      await _diagnostics.watchPictures();
      await _diagnostics.comeBack();
      await rig.playsOn();
      expect((await _diagnostics.pictures())!.picture, isTrue);
    },
    onlyOnIos: true,
    opens: false,
  );

  onEach('a play waits for the return, and a pause takes it back', (
    rig,
    _,
  ) async {
    await rig.engine.pause();
    await _diagnostics.goAway();
    await rig.engine.play();
    await rig.staysPaused(rig.place);
    await _diagnostics.comeBack();
    await rig.playsOn();
    await _diagnostics.goAway();
    await rig.engine.pause();
    await _diagnostics.comeBack();
    await rig.staysPaused(rig.place);
  }, onlyOnIos: true);

  // ---- somebody calls

  onEach('a phone call pauses it, and its end plays on', (rig, _) async {
    addTearDown(() => _diagnostics.phoneCall(isComing: false));
    await _diagnostics.phoneCall(isComing: true);
    await rig.until('it stands', () => rig.now.paused);
    await rig.staysPaused(rig.place);
    await _diagnostics.phoneCall(isComing: false);
    await rig.playsOn();
  }, onlyOnIos: true);

  onEach('a call that ends while the app is away waits for the return', (
    rig,
    _,
  ) async {
    addTearDown(() => _diagnostics.phoneCall(isComing: false));
    await _diagnostics.phoneCall(isComing: true);
    await rig.until('it stands', () => rig.now.paused);
    await _diagnostics.goAway();
    await _diagnostics.phoneCall(isComing: false);
    await rig.staysPaused(rig.place);
    await _diagnostics.comeBack();
    await rig.playsOn();
  }, onlyOnIos: true);

  // ---- the system's controls

  onEach('each button does its work once', (rig, _) async {
    await rig.press('pause');
    await rig.staysPaused(rig.place);
    await rig.press('toggle');
    await rig.playsOn();
    final from = rig.place;
    await rig.press('skip', by: 10);
    await rig.until('it plays', () => rig.plays);
    expect(
      rig.place - from,
      closeToTime(const Duration(seconds: 10), const Duration(seconds: 2)),
    );
    await rig.press('seek', by: 30);
    await rig.until('it plays', () => rig.plays);
    expect(
      rig.place,
      closeToTime(const Duration(seconds: 30), const Duration(seconds: 2)),
    );
    await rig.press('next');
    expect(rig.commands, const [
      RemoteCommand(RemoteAction.pause, handled: true),
      RemoteCommand(RemoteAction.play, handled: true),
      RemoteCommand(RemoteAction.seekForward, handled: true),
      RemoteCommand(
        RemoteAction.seekTo,
        position: Duration(seconds: 30),
        handled: true,
      ),
      RemoteCommand(RemoteAction.next),
    ]);
  });

  onEach('the controls show what plays, and nothing behind a stop', (
    rig,
    origin,
  ) async {
    final poster = await _poster();
    await rig.engine.setMediaMetadata(
      MediaMetadata(title: 'One', subtitle: 'Season 1', artwork: poster),
    );
    var told = await _diagnostics.controls();
    expect((told!.title, told.subtitle), ('One', 'Season 1'));
    expect(told.buttons, containsAll(['play', 'pause', 'skip', 'seek']));
    // Where the app's own center holds the buttons, as on a Mac, the engine leaves this
    // one switched on. Nobody listens to it then, and the system shows no such button.
    if (Platform.isIOS && rig.now.route != 'aether.software') {
      expect(told.buttons, isNot(contains('next')));
    }
    for (var i = 0; i < 20 && told!.artworkWidth == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      told = await _diagnostics.controls();
    }
    expect(told!.artworkWidth, 600);

    // It outlives an open that says nothing of its own.
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    told = await _diagnostics.controls();
    expect((told!.title, told.artworkWidth), ('One', 600));

    await rig.engine.setMediaMetadata(
      const MediaMetadata(title: 'Two', hasNext: true),
    );
    told = await _diagnostics.controls();
    expect(
      (told!.title, told.subtitle, told.artworkWidth),
      ('Two', null, null),
    );
    expect(told.buttons, contains('next'));
    expect(told.buttons, isNot(contains('skip')));

    await rig.engine.setMediaMetadata(null);
    told = await _diagnostics.controls();
    expect(told!.title, isNull);

    await rig.engine.stop();
    await _wait(1);
    told = await _diagnostics.controls();
    expect(told!.title, isNull);
    expect(told.elapsed, isNull);
  });

  // An advert, or a room where another one holds the clock.
  onEach('where the app wants no seek the controls offer none', (
    rig,
    origin,
  ) async {
    expect(rig.now.isSeekable, isTrue);
    for (final canSeek in [false, true]) {
      await rig.engine.setMediaMetadata(
        MediaMetadata(title: 'One', canSeek: canSeek),
      );
      final buttons = (await _diagnostics.controls())!.buttons;
      expect(buttons, containsAll(['play', 'pause']));
      for (final seek in ['skip', 'seek']) {
        expect(buttons, canSeek ? contains(seek) : isNot(contains(seek)));
      }
      final (from, before) = (rig.place, rig.commands.length);
      await _diagnostics.press('skip', by: 60);
      await _diagnostics.press('seek', by: 100);
      await _wait(2);
      await rig.until('it plays', () => rig.plays);
      const near = Duration(seconds: 4);
      if (canSeek) {
        expect(rig.commands, hasLength(before + 2));
        expect(rig.place, closeToTime(const Duration(seconds: 102), near));
      } else {
        expect(rig.commands, hasLength(before), reason: 'they are dropped');
        expect(rig.place, closeToTime(from + const Duration(seconds: 2), near));
        // The app itself may.
        await rig.seekAndLand(const Duration(seconds: 200));
        await rig.playsOn();
      }
    }
  });

  for (final engine in ['aether', 'mpv']) {
    testWidgets('$engine: a film that nobody can seek in offers no seek', (
      tester,
    ) async {
      final origin = await Origin.start('sysnorange');
      await origin.tell('host', {'norange': 1});
      await _diagnostics.sendAllToMpv(engine == 'mpv');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film('prog.mp4'));
      await rig.playsOn();
      expect(rig.now.route, startsWith(engine));
      expect(rig.now.isSeekable, isFalse);
      var told = await _diagnostics.controls();
      expect(told!.buttons, containsAll(['play', 'pause']));
      expect(told.buttons, isNot(contains('seek')));
      expect(told.buttons, isNot(contains('skip')));

      // The next one brings them back.
      await origin.tell('host', {'norange': 0});
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn();
      expect(rig.now.isSeekable, isTrue);
      told = await _diagnostics.controls();
      expect(told!.buttons, containsAll(['play', 'pause', 'skip', 'seek']));
    });
  }

  testWidgets('from one engine to the other the controls go along', (
    tester,
  ) async {
    final origin = await Origin.start('syschange');
    final rig = Rig();
    await rig.show(tester);
    await rig.engine.setMediaMetadata(const MediaMetadata(title: 'One'));
    for (final toMpv in [true, false, true]) {
      await _diagnostics.sendAllToMpv(toMpv);
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn();
      expect(rig.now.route == 'mpv', toMpv);
      expect((await _diagnostics.controls())!.title, 'One');
      final before = rig.commands.length;
      await rig.press('pause');
      await rig.staysPaused(rig.place);
      expect(rig.commands.length, before + 1);
    }
  });
}

/// A picture larger than the controls want one, in a file.
Future<Uri> _poster() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF336699), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(1200, 900);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${Directory.systemTemp.path}/np03_poster.png');
  await file.writeAsBytes(Uint8List.sublistView(bytes!));
  addTearDown(file.delete);
  return file.uri;
}
