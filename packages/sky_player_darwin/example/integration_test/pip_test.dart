// Picture-in-picture, on each route that has it: a file and HLS on
// AetherEngine, and on iOS a film on mpv.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/pip_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
//
// Where a test prints "HOST leave", another app has to come to the front, and
// at "HOST back" this one again: `tool/acceptance/run.sh` does it with simctl.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/channel.dart';
import 'support/films.dart';
import 'support/harness.dart';
import 'support/shelf.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();

/// Somebody does what the tests print.
const _hasHost = bool.fromEnvironment('HOST');

extension on Rig {
  List<bool> get windows => [
    ...heard.whereType<PipChanged>().map((it) => it.active),
  ];

  String get line =>
      [...?heard.whereType<CuesChanged>().lastOrNull?.cues.map((it) => it.text)]
          .join('|');

  List<TrackInfo> get texts => [
    for (final track in engine.tracks)
      if (track.ref.type == TrackType.text) track,
  ];

  /// AetherEngine writes the subtitles into the window on AVPlayer's route
  /// alone. A simulator plays files on the engine's own.
  bool get draws => now.route == 'aether.loopback';

  /// The white points of a line in the window's picture, with the film at
  /// [place]. What comes behind a jump is drawn by what holds then.
  Future<int> inkAt(Duration place) async {
    await engine.play();
    await seekAndLand(place);
    await playsOn(seconds: 1);
    await engine.pause();
    await until('it stands', () => !now.clock.playing);
    return (await _diagnostics.windowInk())!;
  }

  /// False where the device has no such windows, as some simulators.
  Future<bool> opensWindow() async {
    final offers = await _diagnostics.offersPip();
    expect(await engine.enterPictureInPicture(), offers);
    if (!offers) {
      expect(windows, isNot(contains(true)));
      markTestSkipped('this device offers no picture-in-picture');
      return false;
    }
    await until('Dart knows of it', () => windows.lastOrNull ?? false);
    return true;
  }

  Future<void> closesWindow() async {
    await _diagnostics.leavePip();
    await until('the window is gone', () => !(windows.lastOrNull ?? false));
  }
}

void main() {
  startDeviceTests();

  tearDown(() async {
    await _diagnostics.comeBack();
    await _diagnostics.sendAllToMpv(false);
  });

  final films = [
    ('a file', false, (Origin it) => it.film('prog.mkv')),
    (
      'HLS',
      false,
      (Origin it) => RemoteSource(
        uri: it.media('hls/master.m3u8'),
        mediaType: MediaType.hls,
      ),
    ),
    if (Platform.isIOS) ('mpv', true, (Origin it) => it.film('prog.mkv')),
  ];

  for (final (name, isOnMpv, source) in films) {
    void story(
      String what,
      Future<void> Function(Rig rig, PlaybackSource source, Origin origin)
      tell, {
      bool skip = false,
    }) {
      testWidgets(
        '$name: $what',
        (tester) async {
          final origin = await Origin.start('pip');
          await _diagnostics.sendAllToMpv(isOnMpv);
          final rig = Rig();
          await rig.show(tester);
          await rig.open(source(origin));
          await rig.playsOn(seconds: 2);
          expect(rig.engine.capabilities.pip, isTrue);
          await tell(rig, source(origin), origin);
          expect(rig.failures, isEmpty);
        },
        skip: skip,
        timeout: const Timeout(Duration(minutes: 2)),
      );
    }

    story('a window opens and closes, and it plays on', (rig, _, _) async {
      if (!await rig.opensWindow()) return;
      await rig.playsOn(seconds: 3);
      await rig.closesWindow();
      await rig.playsOn(seconds: 2);
      expect(rig.windows, [true, false]);
    });

    story('the next film plays in the same window', (rig, next, _) async {
      if (!await rig.opensWindow()) return;
      await rig.open(next, start: const Duration(seconds: 20));
      await rig.playsOn(seconds: 2);
      expect(rig.place, greaterThan(const Duration(seconds: 20)));
      // This route of AetherEngine has a new layer for each film, and the
      // window goes with the old one.
      final goes = rig.now.route == 'aether.software';
      expect(rig.windows, [true, if (goes) false]);
    });

    story('a stop closes the window', (rig, _, _) async {
      if (!await rig.opensWindow()) return;
      await rig.engine.stop();
      await rig.until('Dart knows it', () => rig.windows.last == false);
      expect(await rig.engine.enterPictureInPicture(), isFalse);
      expect(rig.windows, [true, false]);
    });

    for (final (what, goes) in [
      ('a minimised window', _diagnostics.minimiseWindow),
      ('a hidden app', _diagnostics.hideApp),
      ('an app behind another', _diagnostics.goBehind),
    ]) {
      story('its button brings $what to the front', (rig, _, _) async {
        if (await _diagnostics.isMacInUse()) {
          return markTestSkipped('it would take the keyboard from somebody');
        }
        if (!await rig.opensWindow()) return;
        await goes();
        await waitUntil(
          'it has left the front',
          () async => !await _diagnostics.isInFront(),
        );
        await rig.playsOn(seconds: 2);
        await _diagnostics.restorePip();
        await waitUntil('it is in front', _diagnostics.isInFront);
        await rig.until('the small one goes', () => rig.windows.last == false);
        await rig.playsOn(seconds: 2);
      }, skip: !Platform.isMacOS);
    }

    // Until it is there, the system passes over a word that it should go.
    story('a window that is still coming can go', (rig, next, _) async {
      if (!await rig.opensWindow()) return;
      await rig.closesWindow();
      await rig.engine.setAutoPip(Platform.isIOS);
      for (final withItsFilm in [false, true, true]) {
        await rig.playsOn(seconds: 2);
        final comes = rig.engine.events.firstWhere(
          (it) => it is PipChanged && it.active,
        );
        final answer = rig.engine.enterPictureInPicture();
        await comes;
        if (withItsFilm) {
          await rig.engine.stop();
          await rig.open(next);
        } else {
          await _diagnostics.leavePip();
        }
        await answer;
        await rig.until('it has gone', () => rig.windows.last == false);
        await rig.playsOn(seconds: 3);
        expect(rig.windows.last, isFalse);
        expect(await rig.opensWindow(), isTrue);
        await rig.closesWindow();
      }
      expect(rig.heard.whereType<RemoteCommand>(), isEmpty);
    });

    story('one that is asked for while another goes comes', (rig, _, _) async {
      if (!await rig.opensWindow()) return;
      await _diagnostics.leavePip();
      expect(await rig.engine.enterPictureInPicture(), isTrue);
      await rig.until('it is there', () => rig.windows.length == 3);
      expect(rig.windows, [true, false, true]);
      await rig.playsOn(seconds: 2);
      expect(rig.windows.last, isTrue);
      await rig.closesWindow();
    });

    story('in a window it plays on behind another app', (rig, _, _) async {
      if (!await rig.opensWindow()) return;
      await _diagnostics.goAway();
      await rig.playsOn(seconds: 3);
      expect(rig.now.paused, isFalse);
      await rig.closesWindow();
      await rig.until('nobody sees it any more', () => rig.now.paused);
      await _diagnostics.comeBack();
      await rig.playsOn(seconds: 2);
    }, skip: !Platform.isIOS);

    story('it goes into a window as the app leaves', (rig, _, _) async {
      if (!await rig.opensWindow()) return;
      await rig.closesWindow();
      await rig.engine.setAutoPip(true);
      await rig.playsOn(seconds: 2);
      // For the script beside this test.
      // ignore: avoid_print
      print('HOST leave');
      await rig.until('the window is there', () => rig.windows.contains(true));
      await rig.playsOn(seconds: 5);
      expect(rig.now.paused, isFalse);
      // ignore: avoid_print
      print('HOST back');
      await rig.until('the window is gone', () => rig.windows.last == false);
      await rig.playsOn(seconds: 2);
    }, skip: !Platform.isIOS || !_hasHost);

    // The second player may get the mpv of the first, with its layer.
    testWidgets('$name: the film after a closed window has one of its own', (
      tester,
    ) async {
      final origin = await Origin.start('pip');
      await _diagnostics.sendAllToMpv(isOnMpv);
      for (var player = 0; player < 2; player++) {
        final rig = Rig();
        await rig.show(tester);
        for (var film = 0; film < 2; film++) {
          await rig.open(source(origin));
          await rig.playsOn(seconds: 3);
          if (!await rig.opensWindow()) return;
          if (film == 0) await rig.engine.stop();
        }
        // The old window says "pause" on its way out.
        expect(rig.heard.whereType<RemoteCommand>(), isEmpty);
        expect(rig.windows, [true, false, true]);
        expect(rig.failures, isEmpty);
        await rig.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  // The system closes a window whose film is exchanged for one that it can't
  // reach. What is loaded plays for up to 20 s, then it stands for 15 s before
  // the first try, and the next ones follow by themselves.
  const time = Duration(seconds: 50);
  bool isIn(AppLifecycleState state) =>
      WidgetsBinding.instance.lifecycleState == state;
  final faults = <(String, bool, Future<void> Function(Channel))>[
    ('its server is away', false, (it) => it.isGone(time)),
    ('its server is away, behind another app', true, (it) => it.isGone(time)),
    // The master comes from somewhere else, as from a cache.
    (
      'its variants are away',
      false,
      (it) {
        it.refuses(HttpStatus.serviceUnavailable, time, what: 'picture');
        return Future<void>.delayed(time);
      },
    ),
  ];
  for (final (what, isBehind, breaks) in faults) {
    testWidgets(
      'a channel keeps its window while $what',
      (tester) async {
        final origin = await Origin.start('away');
        final channel = await Channel.open(origin.media);
        addTearDown(channel.close);
        final rig = Rig();
        await rig.show(tester);
        await rig.open(
          RemoteSource(
            uri: channel.uri,
            mediaType: MediaType.hls,
            isLiveHint: true,
          ),
        );
        await rig.playsOn(seconds: 3);
        if (!await rig.opensWindow()) return;
        // For the script beside this test.
        if (isBehind) {
          // ignore: avoid_print
          print('HOST leave');
          await rig.until('it is away', () => isIn(AppLifecycleState.paused));
        }
        await rig.playsOn(seconds: 3);
        var isAway = true;
        final away = breaks(channel).then((_) => isAway = false);
        await rig.until(
          'the app hears of it',
          () => rig.failures.isNotEmpty,
          limit: time,
        );
        expect(isAway, isTrue, reason: 'nobody has tried in vain');
        await away;
        await rig.playsOn(seconds: 5);
        expect(rig.windows, [true]);
        expect(rig.failures.map((it) => it.recoverable), [true]);
        expect(rig.now.route, 'aether.bypass');
        if (isBehind) {
          // Until then the system passes over a word that the window should go.
          // ignore: avoid_print
          print('HOST back');
          await rig.until('it is back', () => isIn(AppLifecycleState.resumed));
        }
        await rig.playsOn(seconds: 2);
        await rig.closesWindow();
      },
      skip: isBehind && (!Platform.isIOS || !_hasHost),
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }

  // It was exchanged for the film in the window before anybody knew that it
  // leads nowhere, and the system closed the window.
  for (final (what, kind, breaks)
      in <(String, FailureKind, void Function(Channel))>[
        (
          'whose link has run out',
          FailureKind.expired,
          (it) => it.refuses(HttpStatus.forbidden, const Duration(minutes: 2)),
        ),
        (
          'whose server is away',
          FailureKind.network,
          (it) => unawaited(it.isGone(const Duration(minutes: 2))),
        ),
      ]) {
    testWidgets('a source $what leaves the window to the next one', (
      tester,
    ) async {
      final origin = await Origin.start('dead');
      final channel = await Channel.open(origin.media);
      addTearDown(channel.close);
      breaks(channel);
      PlaybackSource film(Uri uri, {required bool isLive}) =>
          RemoteSource(uri: uri, mediaType: MediaType.hls, isLiveHint: isLive);
      final good = film(origin.media('hls/master.m3u8'), isLive: false);
      final rig = Rig();
      await rig.show(tester);
      await rig.open(good, start: const Duration(seconds: 30));
      await rig.playsOn(seconds: 2);
      if (!await rig.opensWindow()) return;
      final before = rig.heard.length;
      await rig.engine.open(
        film(channel.uri, isLive: true),
        budget: deviceBudget,
      );
      await rig.until(
        'the app hears of it',
        () => rig.failures.any((it) => !it.recoverable),
        limit: const Duration(seconds: 90),
      );
      expect(rig.failures.last.kind, kind);
      expect(rig.now.state, PlaybackState.failed);
      expect(
        rig.heard
            .skip(before)
            .whereType<PlayerSnapshot>()
            .map((it) => (it.duration, it.clock.now)),
        everyElement((Duration.zero, Duration.zero)),
        reason: 'that is the film before',
      );
      await rig.engine.open(good, budget: deviceBudget);
      await rig.playsOn(seconds: 3);
      expect(rig.windows, [true]);
      await rig.closesWindow();
    }, timeout: const Timeout(Duration(minutes: 3)));
  }

  // The app gives a host that has played half a minute before it goes to the
  // next one.
  for (final isBehind in [false, true]) {
    final where = isBehind ? ', behind another app' : '';
    testWidgets(
      'a film that has failed keeps its window for half a minute$where',
      (tester) async {
        final origin = await Origin.start('failed');
        final channel = await Channel.open(origin.media);
        addTearDown(channel.close);
        final rig = Rig();
        await rig.show(tester);
        await rig.open(
          RemoteSource(
            uri: channel.uri,
            mediaType: MediaType.hls,
            isLiveHint: true,
          ),
        );
        await rig.playsOn(seconds: 3);
        if (!await rig.opensWindow()) return;
        // For the script beside this test.
        if (isBehind) {
          // ignore: avoid_print
          print('HOST leave');
          await rig.until('it is away', () => isIn(AppLifecycleState.paused));
        }
        channel.refuses(HttpStatus.forbidden, const Duration(minutes: 5));
        await rig.until(
          'the app hears of it',
          () => rig.failures.any((it) => !it.recoverable),
          limit: const Duration(seconds: 90),
        );
        await Future<void>.delayed(const Duration(seconds: 33));
        expect(rig.windows, [true]);
        await rig.open(
          RemoteSource(
            uri: origin.media('hls/master.m3u8'),
            mediaType: MediaType.hls,
          ),
        );
        await rig.playsOn(seconds: 3);
        expect(rig.windows, [true]);
        if (isBehind) {
          // ignore: avoid_print
          print('HOST back');
          await rig.until('it is back', () => isIn(AppLifecycleState.resumed));
          await rig.playsOn(seconds: 2);
        }
        await rig.closesWindow();
      },
      skip: isBehind && (!Platform.isIOS || !_hasHost),
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }

  // AVPlayer has no track for its picture and says nothing. In the window that
  // is a black picture with sound. mpv has a window of its own only on iOS, and
  // opens none from behind another app.
  for (final isBehind in [false, true]) {
    final where = isBehind ? ', behind another app' : '';
    testWidgets(
      'a film without its picture leaves the window to another$where',
      (tester) async {
        final origin = await Origin.start('unshown');
        final good = RemoteSource(
          uri: origin.media('hls/master.m3u8'),
          mediaType: MediaType.hls,
        );
        final rig = Rig();
        await rig.show(tester);
        await rig.open(good);
        await rig.playsOn(seconds: 3);
        if (!await rig.opensWindow()) return;
        // For the script beside this test.
        if (isBehind) {
          // ignore: avoid_print
          print('HOST leave');
          await rig.until('it is away', () => isIn(AppLifecycleState.paused));
        }
        final clock = Stopwatch()..start();
        await rig.open(
          RemoteSource(
            uri: origin.media('formats/hevc_ts/master.m3u8'),
            mediaType: MediaType.hls,
          ),
        );
        if (Platform.isIOS && !isBehind) {
          await rig.until(
            'mpv plays it',
            () => rig.now.route == 'mpv' && rig.plays,
          );
          await rig.playsOn(seconds: 3);
          expect(rig.failures.where((it) => !it.recoverable), isEmpty);
          expect(rig.windows, [true, false]);
        } else {
          await rig.until(
            'the app hears of it',
            () => rig.failures.any((it) => !it.recoverable),
          );
          expect(rig.failures.last.kind, FailureKind.decoder);
          expect(rig.now.route, isNot('mpv'));
          await rig.open(good);
          await rig.playsOn(seconds: 3);
          expect(rig.windows, [true]);
        }
        debugPrint('PIP without its picture$where: ${clock.elapsed}');
        if (isBehind) {
          // ignore: avoid_print
          print('HOST back');
          await rig.until('it is back', () => isIn(AppLifecycleState.resumed));
        }
        if (rig.windows.last) await rig.closesWindow();
      },
      skip: isBehind && (!Platform.isIOS || !_hasHost),
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }

  testWidgets('the engine draws the subtitles in the window', (tester) async {
    final origin = await Origin.start('lines');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn(seconds: 2);
    await rig.engine.selectTrack(rig.texts.first.ref);
    await rig.until('the app writes a line', () => rig.line.isNotEmpty);
    expect(await _diagnostics.outsideSubtitles(), isFalse);
    if (!await rig.opensWindow()) return;
    await rig.until('the app writes none', () => rig.line.isEmpty);
    if (rig.draws) {
      await waitUntil('the engine draws', _diagnostics.outsideSubtitles);
    }
    // For a script beside this test, which takes a picture of the screen.
    // ignore: avoid_print
    print('HOST picture window');
    await rig.playsOn(seconds: 5);
    await rig.engine.selectTrack(rig.texts.last.ref);
    await rig.playsOn(seconds: 5);
    expect(await _diagnostics.outsideSubtitles(), rig.draws);
    expect(rig.line, isEmpty);
    await rig.closesWindow();
    await rig.until('the app writes again', () => rig.line.isNotEmpty);
    expect(await _diagnostics.outsideSubtitles(), isFalse);
    expect(rig.failures, isEmpty);
  });

  // Where AetherEngine decodes a film itself it writes the lines into the
  // window's picture as it has them, and a styled one with all its codes.
  for (final (where, film, beside) in [
    ('in a film', 'accept/ass.mkv', null),
    ('beside a film', 'prog.mkv', 'accept/styled.ass'),
  ]) {
    testWidgets('a styled subtitle $where leaves no codes in the window', (
      tester,
    ) async {
      final origin = await Origin.start('codes');
      final shelf = await Shelf.open();
      final plain = ExternalSubtitle(
        uri: shelf.put('a.srt', text: '1\n0:0:0,0 --> 0:0:59,0\nHHHHHHHH\n'),
      );
      const place = Duration(seconds: 11);
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film(film));
      await rig.playsOn(seconds: 1);
      if (rig.now.route != 'aether.software') {
        return markTestSkipped('AVPlayer has the lines without their codes');
      }
      if (beside != null) {
        final file = ExternalSubtitle(uri: origin.media(beside));
        expect(await rig.engine.addSubtitle(file), isTrue);
      }
      final styled = beside == null ? rig.texts.first : rig.texts.last;
      await rig.engine.selectTrack(styled.ref);
      if (!await rig.opensWindow()) return;
      expect(await rig.inkAt(place), 0);
      // For a script beside this test, which takes a picture of the screen.
      // ignore: avoid_print
      print('HOST picture codes $where');

      // Another one is chosen while the window is open, and the first again.
      expect(await rig.engine.addSubtitle(plain), isTrue);
      expect(await rig.inkAt(place), greaterThan(0));
      // The window has no line at all while one of the two would have codes.
      await rig.engine.selectSecondarySubtitle(styled.ref);
      expect(await rig.inkAt(place), 0);
      await rig.engine.selectSecondarySubtitle(null);
      expect(await rig.inkAt(place), greaterThan(0));
      await rig.engine.selectTrack(styled.ref);
      expect(await rig.inkAt(place), 0);

      // In the app it has its own style, as before.
      await rig.closesWindow();
      await waitUntil(
        'the player draws it',
        () async => (await _diagnostics.drawnSubtitles()).isNotEmpty,
      );

      // The window goes with its film, and what held for it as well.
      await rig.engine.play();
      expect(await rig.opensWindow(), isTrue);
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn(seconds: 1);
      expect(await rig.engine.addSubtitle(plain), isTrue);
      expect(await rig.opensWindow(), isTrue);
      expect(await rig.inkAt(place), greaterThan(0));
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  testWidgets('a subtitle made of pictures is not read for the window', (
    tester,
  ) async {
    final origin = await Origin.start('pgs');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('accept/pgs.mkv'));
    await rig.playsOn(seconds: 2);
    await rig.engine.selectTrack(rig.texts.first.ref);
    if (!await rig.opensWindow()) return;
    await rig.playsOn(seconds: 3);
    expect(await _diagnostics.outsideSubtitles(), isFalse);
    expect(await _diagnostics.drawnSubtitles(), isEmpty);
    await rig.closesWindow();
    expect(rig.failures, isEmpty);
  });

  testWidgets('what the window showed is over with the film', (tester) async {
    final origin = await Origin.start('over');
    final rig = Rig();
    await rig.show(tester);
    Future<void> opens(String film) async {
      await rig.open(origin.film(film));
      await rig.playsOn(seconds: 2);
      await rig.engine.selectTrack(rig.texts.first.ref);
    }

    await opens('prog.mkv');
    if (!await rig.opensWindow()) return;
    if (rig.draws) {
      await waitUntil('the engine draws', _diagnostics.outsideSubtitles);
    }
    // This one's subtitles are pictures, and the engine must not read those.
    await opens('accept/pgs.mkv');
    await rig.playsOn(seconds: 2);
    expect(await _diagnostics.outsideSubtitles(), isFalse);
    await opens('prog.mkv');
    if (rig.draws) {
      await waitUntil('the engine draws again', _diagnostics.outsideSubtitles);
    }

    await rig.engine.stop();
    await opens('prog.mkv');
    await rig.until('the app writes a line', () => rig.line.isNotEmpty);
    expect(await _diagnostics.outsideSubtitles(), isFalse);
    expect(rig.failures, isEmpty);
  });

  testWidgets('with nothing open there is no window', (tester) async {
    final rig = Rig();
    await rig.show(tester);
    expect(await rig.engine.enterPictureInPicture(), isFalse);
    expect(rig.windows, isEmpty);
  });
}
