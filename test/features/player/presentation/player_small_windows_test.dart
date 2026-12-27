// The whole player in the three kinds of small window: one too small for the
// bars, Android's picture-in-picture, which is the app itself, and Apple's, which
// stands beside it.
import 'dart:ui' show SemanticsAction;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons, NfSpinner;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/app_in_pip.dart';
import 'package:skystream/features/player/presentation/screen/film_elsewhere_note.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/whole_player.dart';
import '../vlc_screen_harness.dart';

/// Half a phone in split screen, a strip of one, and a desktop window as small
/// as somebody can pull it.
const _small = Size(260, 180);
const _strip = Size(390, 110);

final _back = find.byKey(PlayerKeys.backButton);
final _play = playerButton(PlayerStop.playPause);
final _bars = find.byKey(PlayerKeys.bottomBar);
final _smallBar = find.byKey(PlayerKeys.smallWindow);
final _note = find.byKey(PlayerKeys.elsewhere);
const _elsewhere = 'Playing in picture-in-picture';
const _bringBack = 'Bring the picture back';

/// All that can be pressed, by its name.
List<String> _offered(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    if (node.getSemanticsData() case final data
        when data.hasAction(SemanticsAction.tap))
      data.label.isEmpty ? data.tooltip : data.label,
];

final _torrent = TorrentStatus(
  title: 'Harbour Lights 1080p',
  status: 'Torrent working',
  downloadSpeed: 2500000,
  uploadSpeed: 0,
  seeds: 142,
  peers: 180,
  totalSize: 1000000000,
  bytesRead: 3000000,
  loadedBytes: 250000000,
  data: const {},
);

/// Something to skip for the whole film.
final _skip = SkipSegment(startTime: 0, endTime: 5000, type: SkipType.intro);

/// On Android the engine has no small window: the app is it.
final EngineCapabilities _android = FakePlayerEngine.everything.copyWith(
  pip: false,
);

WholePlayer _phone() => WholePlayer(Seat.phone, capabilities: _android);
WholePlayer _iPhone() => WholePlayer(Seat.phone);

/// The window is pulled to [size], and the moment is over in which that could
/// have been picture-in-picture.
Future<void> _pull(WidgetTester tester, WholePlayer player, Size size) async {
  player.resize(tester, size);
  await tester.pump();
  await tester.pump(AppInPip.apart);
  await settle(tester);
}

void main() {
  // The system tells the whole app of such a tap, and the Scaffold under the
  // status bar takes its list to the top. The player's own is no page.
  playerTest(
    "a tap on the iPad's status bar leaves the card at the end where it is",
    () => WholePlayer(Seat.tablet, episode: firstEpisode),
    platform: TargetPlatform.iOS,
    (tester, player) async {
      // Its largest letters, in a window beside another app's.
      tester.platformDispatcher.textScaleFactorTestValue = 3.1;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      player.resize(tester, const Size(560, 420));
      await tester.pump();
      await player.nearTheEnd(tester);
      filmControls(tester).press(PlayerStop.notNext);
      await player.end(tester);
      final card = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(PlayerKeys.endedCard),
          matching: find.byType(Scrollable),
        ),
      );
      final last = card.position.maxScrollExtent;
      expect(last, greaterThan(0));
      card.position.jumpTo(last);
      await tester.pump();

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.statusBar.name,
        SystemChannels.statusBar.codec.encodeMethodCall(
          const MethodCall('handleScrollToTop'),
        ),
        (_) {},
      );
      await settle(tester);
      expect(card.position.pixels, last);
    },
  );

  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  group('a window too small for the bars', () {
    for (final seat in [Seat.phone, Seat.tablet, Seat.desktop]) {
      for (final size in [_small, _strip]) {
        playerTest(
          'has Back and Play/Pause and nothing else: ${seat.name}, '
          '${size.width.round()} x ${size.height.round()}',
          () => WholePlayer(
            seat,
            capabilities: _android,
            episode: secondEpisode,
            leftAt: true,
            segments: [_skip],
          ),
          (tester, player) async {
            await player.seeds(tester, _torrent);
            filmControls(tester).press(PlayerStop.torrentStats);
            await settle(tester);
            expect(find.byKey(PlayerKeys.torrentStatsCard), findsOneWidget);
            expect(find.byKey(PlayerKeys.resumeHint), findsOneWidget);
            await _pull(tester, player, size);
            filmControls(tester).readout.say(const SaidVolume(40));
            await tester.pump();

            expect(_offered(tester), ['Back', 'Pause']);
            expect(_bars, findsNothing);
            for (final gone in [
              find.byKey(PlayerKeys.torrentStatsCard),
              find.byKey(PlayerKeys.resumeHint),
              find.byKey(PlayerKeys.skipChip),
              find.byType(Text),
            ]) {
              expect(gone, findsNothing);
            }
            for (final button in [_back, _play]) {
              final at = tester.getRect(button);
              expect(
                at.shortestSide,
                greaterThanOrEqualTo(seat.isTouch ? 48 : 24),
              );
              expect(
                (Offset.zero & size).expandToInclude(at),
                Offset.zero & size,
              );
            }
            // All of it is back in a window with room.
            await _pull(tester, player, seat.window);
            playerHooks(tester).debugChrome.poke();
            await settle(tester);
            expect(_bars, findsOneWidget);
            expect(_smallBar, findsNothing);
            expect(find.byKey(PlayerKeys.torrentStatsCard), findsOneWidget);
          },
        );
      }
    }

    playerTest(
      'a tap on the picture puts the two away and brings them, and their time '
      'runs out',
      _phone,
      (tester, player) async {
        await _pull(tester, player, _small);
        const picture = Offset(30, 150);
        if (!chromeShown(tester)) {
          await tester.tapAt(picture);
          await settle(tester);
        }
        expect(_play, findsOneWidget);
        await tester.tapAt(picture);
        await settle(tester);
        expect(_play, findsNothing);
        expect(_offered(tester), ['Show controls']);
        await tester.tapAt(picture);
        await settle(tester);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Pause')),
          isSemantics(label: 'Pause', isButton: true, isLiveRegion: false),
        );
        await tester.tap(_play);
        await settle(tester);
        expect(told(player.engine), ['pause']);
        await report(tester, player.engine, paused: true);
        await settle(tester);
        expect(_offered(tester), ['Back', 'Play']);
        // TalkBack says no new name by itself.
        expect(
          tester.getSemantics(find.bySemanticsLabel('Play')),
          isSemantics(label: 'Play', isButton: true, isLiveRegion: true),
        );
        // A paused film keeps them.
        await tester.pump(const Duration(seconds: 6));
        expect(_play, findsOneWidget);
        await tester.tap(_play);
        await report(tester, player.engine);
        await player.hide(tester);
        expect(_play, findsNothing);
      },
    );

    playerTest(
      'Back leaves the player',
      () => WholePlayer(Seat.phone, capabilities: _android, lookingBack: true),
      (tester, player) async {
        await _pull(tester, player, _small);
        filmControls(tester).ui.chrome.poke();
        await settle(tester);
        await tester.tap(_back);
        await settle(tester);
        expect(find.byKey(PlayerKeys.screen), findsNothing);
      },
    );

    playerTest(
      'the keys go on working, and Tab and the arrows find Play/Pause',
      () => WholePlayer(Seat.desktop, capabilities: _android),
      (tester, player) async {
        await _pull(tester, player, _small);
        player.engine.calls.clear();
        await player.key(tester, LogicalKeyboardKey.space);
        expect(told(player.engine), ['pause']);
        await report(tester, player.engine, paused: true);
        await player.key(tester, LogicalKeyboardKey.keyK);
        expect(told(player.engine), ['pause', 'play']);
        await report(tester, player.engine);
        await player.key(tester, LogicalKeyboardKey.arrowRight);
        expect(told(player.engine).last, startsWith('seek:'));
        for (final stop in ['player-back', PlayerKeys.playPauseFocus]) {
          await player.key(tester, LogicalKeyboardKey.tab);
          expect(FocusManager.instance.primaryFocus?.debugLabel, stop);
        }
        player.engine.calls.clear();
        await player.key(tester, LogicalKeyboardKey.enter);
        expect(told(player.engine), ['pause']);
      },
    );

    playerTest(
      'the next episode comes with no card, and at the end Play starts the film '
      'over',
      () => WholePlayer(
        Seat.desktop,
        capabilities: _android,
        episode: secondEpisode,
      ),
      (tester, player) async {
        await _pull(tester, player, _small);
        await player.end(tester);
        expect(player.view(tester).ended, isNotNull);
        expect(_offered(tester), ['Back', 'Play']);
        player.engine.calls.clear();
        await player.key(tester, LogicalKeyboardKey.space);
        expect(opens(player.engine), hasLength(1));
        expect(player.view(tester).ended, isNull);
        await firstFrame(tester, player.engine);
        await player.end(tester);
        player.engine.calls.clear();
        await tester.tap(_play);
        await settle(tester);
        expect(opens(player.engine), hasLength(1));
      },
    );

    playerTest(
      'a window that grows at the end has its card',
      () => WholePlayer(Seat.desktop, capabilities: _android),
      (tester, player) async {
        await _pull(tester, player, _small);
        await player.end(tester);
        expect(find.byKey(PlayerKeys.endedCard), findsNothing);
        await _pull(tester, player, Seat.desktop.window);
        expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
        expect(_play, findsNothing);
      },
    );

    playerTest(
      'there is the wait before the first picture, and Back',
      () => WholePlayer(Seat.phone, capabilities: _android),
      plays: false,
      (tester, player) async {
        await _pull(tester, player, _small);
        expect(find.byType(NfSpinner), findsOneWidget);
        expect(find.byType(Text), findsNothing);
        expect(_offered(tester), ['Back']);
        for (var source = 0; source < 2; source++) {
          player.engine.fail(FailureKind.source);
          await settle(tester);
          await tester.pump(const Duration(seconds: 3));
        }
        expect(_offered(tester), ['Back', 'Try again']);
      },
    );

    playerTest('a locked one has the chip that unlocks it', _phone, (
      tester,
      player,
    ) async {
      filmControls(tester).ui.locked.value = true;
      await _pull(tester, player, _small);
      filmControls(tester).ui.chrome.poke();
      await settle(tester);
      expect(_play, findsNothing);
      final chip = find.byKey(PlayerKeys.unlockChip);
      final at = tester.getRect(chip);
      expect((Offset.zero & _small).expandToInclude(at), Offset.zero & _small);
      await tester.tap(chip);
      await settle(tester);
      expect(_play, findsOneWidget);
    });
  });

  group('Android\'s small window, which is the app itself', () {
    const pip = Size(240, 135);

    /// A frame at a time for [time], and nothing over the film in any of them.
    Future<void> bare(WidgetTester tester, [int frames = 25]) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byKey(PlayerKeys.controls), findsNothing, reason: '$i');
        expect(_smallBar, findsNothing, reason: '$i');
        expect(find.byKey(PlayerKeys.startupView), findsNothing, reason: '$i');
        expect(_note, findsNothing, reason: '$i');
      }
    }

    for (final sizeFirst in [true, false]) {
      playerTest(
        'nothing flashes as it comes and goes, '
        '${sizeFirst ? 'the size' : 'the word'} first',
        _phone,
        (tester, player) async {
          final surface = tester.element(
            find.byKey(PlayerKeys.video, skipOffstage: false),
          );
          Future<void> step({required bool size, required bool into}) async {
            if (size) {
              player.resize(tester, into ? pip : player.seat.window);
            } else {
              await player.systemPip(tester, on: into);
            }
          }

          await step(size: sizeFirst, into: true);
          await bare(tester);
          await step(size: !sizeFirst, into: true);
          await bare(tester, 120);
          expect(player.view(tester).appInPip, isTrue);

          await step(size: sizeFirst, into: false);
          await bare(tester);
          await step(size: !sizeFirst, into: false);
          await tester.pump();
          playerHooks(tester).debugChrome.poke();
          await settle(tester);
          expect(_bars, findsOneWidget);
          expect(
            tester.element(find.byKey(PlayerKeys.video, skipOffstage: false)),
            same(surface),
          );
        },
      );
    }

    playerTest(
      'a film that was paused in it, or as it was closed, stands under its '
      'controls',
      _phone,
      (tester, player) async {
        for (final afterwards in [false, true]) {
          await report(tester, player.engine);
          await player.hide(tester);
          expect(chromeShown(tester), isFalse);
          player.resize(tester, pip);
          await player.systemPip(tester, on: true);
          await settle(tester);
          expect(playerHooks(tester).debugFilm, isNull);
          // Closing it ends the small window first and pauses the film then,
          // and the app draws nothing until somebody opens it again.
          if (afterwards) {
            await player.systemPip(tester, on: false);
            await report(tester, player.engine, paused: true);
          } else {
            await report(tester, player.engine, paused: true);
            await player.systemPip(tester, on: false);
          }
          player.resize(tester, player.seat.window);
          await settle(tester);
          expect(_bars, findsOneWidget, reason: 'closed: $afterwards');
          await tester.pump(const Duration(seconds: 6));
          expect(_bars, findsOneWidget);
        }
      },
    );

    playerTest(
      'nothing in it can be pressed where no film starts, and the system\'s '
      'Play tries again',
      _phone,
      plays: false,
      (tester, player) async {
        player.resize(tester, pip);
        await player.systemPip(tester, on: true);
        await settle(tester);
        expect(_offered(tester), isEmpty);
        for (var source = 0; source < 2; source++) {
          player.engine.fail(FailureKind.source);
          await settle(tester);
          await tester.pump(const Duration(seconds: 3));
        }
        expect(find.byIcon(NfIcons.alert), findsOneWidget);
        expect(_offered(tester), isEmpty);

        player.engine.calls.clear();
        await player.systemPlays(tester);
        expect(opens(player.engine), hasLength(1));

        await player.systemPip(tester, on: false);
        player.resize(tester, player.seat.window);
        await settle(tester);
        expect(_offered(tester), contains('Back'));
      },
    );

    group('says that the film waits:', () {
      final sign = find.byKey(PlayerKeys.statusNotice);
      final spins = find.descendant(of: sign, matching: find.byType(NfSpinner));
      var serverAnswers = false;

      setUp(() => serverAnswers = false);

      WholePlayer onPhone() => WholePlayer(
        Seat.phone,
        capabilities: _android,
        overrides: [
          sourceCheckProvider.overrideWithValue(
            (stream) async =>
                serverAnswers ? await answeringCheck(stream) : noAnswer,
          ),
        ],
      );

      Future<void> seconds(WidgetTester tester, int count) async {
        for (var s = 0; s < count; s++) {
          await tester.pump(const Duration(seconds: 1));
        }
      }

      /// The film stands at two minutes, in the small window.
      Future<void> shrink(WidgetTester tester, WholePlayer player) async {
        await report(
          tester,
          player.engine,
          position: const Duration(minutes: 2),
        );
        await player.hide(tester);
        player.resize(tester, pip);
        await player.systemPip(tester, on: true);
        await settle(tester);
        expect(sign, findsNothing);
      }

      playerTest(
        'for its server, for the network, and until it plays again',
        onPhone,
        (tester, player) async {
          final engine = player.engine;
          await shrink(tester, player);

          // The engine tries by itself, and nobody else says anything.
          await report(tester, engine, state: PlaybackState.buffering);
          engine.fail(FailureKind.network, recoverable: true);
          await seconds(tester, 1);
          expect(spins, findsOneWidget);
          expect(tester.getCenter(sign), pip.center(Offset.zero));
          expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
          expect(find.byType(Text), findsNothing);
          expect(_offered(tester), isEmpty);

          // The network goes, and the engine tries on: Android's does so for as
          // long as there is none.
          await sendConnectivity(tester, const ['none']);
          await seconds(tester, 1);
          expect(spins, findsNothing);
          expect(find.byIcon(Icons.wifi_off_outlined), findsOneWidget);
          expect(find.bySemanticsLabel('Waiting for network…'), findsOneWidget);
          await sendConnectivity(tester, const ['wifi']);
          await seconds(tester, 1);
          expect(spins, findsOneWidget);
          await sendConnectivity(tester, const ['none']);

          // It gives up, and there is no network either.
          engine.fail(FailureKind.network);
          await seconds(tester, 2);
          expect(spins, findsNothing);
          expect(find.byIcon(Icons.wifi_off_outlined), findsOneWidget);
          expect(find.bySemanticsLabel('Waiting for network…'), findsOneWidget);

          // The network is back, and the server is not.
          await sendConnectivity(tester, const ['wifi']);
          await seconds(tester, 3);
          expect(spins, findsOneWidget);
          expect(find.bySemanticsLabel('Reconnecting…'), findsOneWidget);

          engine.calls.clear();
          serverAnswers = true;
          await seconds(tester, 12);
          expect(opens(engine), hasLength(1));
          expect(spins, findsOneWidget);
          await firstFrame(tester, engine);
          await settle(tester);
          expect(sign, findsNothing);
        },
      );

      playerTest(
        'for the first picture of the source that takes over',
        onPhone,
        (tester, player) async {
          final engine = player.engine;
          serverAnswers = true;
          await shrink(tester, player);
          engine.fail(FailureKind.source);
          await seconds(tester, 3);
          expect(
            opens(engine).last,
            startsWith('open:https://site.test/b.mp4'),
          );
          expect(player.view(tester).pictureUp, isFalse);
          expect(spins, findsOneWidget);
          expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
          await firstFrame(tester, engine);
          await settle(tester);
          expect(sign, findsNothing);
        },
      );
    });

    playerTest('one that plays on comes back with a bare picture', _phone, (
      tester,
      player,
    ) async {
      await player.hide(tester);
      await player.systemPip(tester, on: true);
      await settle(tester);
      await player.systemPip(tester, on: false);
      await settle(tester);
      expect(chromeShown(tester), isFalse);
    });

    playerTest('a locked screen is as locked after it', _phone, (
      tester,
      player,
    ) async {
      final chip = find.byKey(PlayerKeys.unlockChip);
      filmControls(tester).ui.locked.value = true;
      await player.hide(tester);
      await player.systemPip(tester, on: true);
      await settle(tester);
      expect(playerHooks(tester).debugFilm, isNull);
      expect(chip, findsNothing);
      await player.systemPip(tester, on: false);
      await settle(tester);
      expect(filmControls(tester).ui.locked.value, isTrue);
      await tester.tapAt(player.seat.window.center(Offset.zero));
      await settle(tester);
      expect(chip, findsOneWidget);
      expect(_bars, findsNothing);
      await tester.tap(chip);
      await settle(tester);
      expect(_bars, findsOneWidget);
    });

    playerTest(
      'the lock has no chip in it where no film starts either',
      _phone,
      (tester, player) async {
        filmControls(tester).ui.locked.value = true;
        player.resize(tester, pip);
        await player.systemPip(tester, on: true);
        for (var source = 0; source < 2; source++) {
          player.engine.fail(FailureKind.source);
          await settle(tester);
          await tester.pump(const Duration(seconds: 3));
        }
        expect(find.byIcon(NfIcons.alert), findsOneWidget);
        playerHooks(tester).debugChrome.poke();
        await tester.pump();
        expect(find.byKey(PlayerKeys.unlockChip), findsNothing);
        expect(_offered(tester), isEmpty);
      },
    );

    playerTest(
      'the panel or the dial that stood open is closed as it begins',
      _phone,
      (tester, player) async {
        for (final (stop, over) in const [
          (PlayerStop.options, PlayerKeys.panel),
          (PlayerStop.volume, PlayerKeys.sliderDialog),
        ]) {
          filmControls(tester).press(stop);
          await settle(tester);
          expect(find.byKey(over), findsOneWidget);
          await player.systemPip(tester, on: true);
          await settle(tester);
          expect(find.byKey(over), findsNothing, reason: stop.name);
          expect(find.byKey(PlayerKeys.screen), findsOneWidget);
          await player.systemPip(tester, on: false);
          await settle(tester);
          expect(find.byKey(over), findsNothing, reason: stop.name);
          expect(playerHooks(tester).debugFilm, isNotNull);
        }
      },
    );
  });

  group('Apple\'s small window, which stands beside the app', () {
    for (final seat in [Seat.phone, Seat.uprightPhone, Seat.tablet]) {
      playerTest(
        'the page stays, and says where the picture is: ${seat.name}',
        () => WholePlayer(seat),
        platform: TargetPlatform.iOS,
        (tester, player) async {
          expect(_note, findsNothing);
          filmControls(tester).press(PlayerStop.pip);
          await settle(tester);
          expect(told(player.engine), ['pip']);
          expect(player.view(tester).inPip, isTrue);
          expect(player.view(tester).appInPip, isFalse);
          expect(find.text(_elsewhere), findsOneWidget);
          expect(_bars, findsOneWidget);
          expect(find.byKey(PlayerKeys.backButton), findsOneWidget);
          expect(playerButton(PlayerStop.pip), findsNothing);
          // There is no picture they could cover.
          await tester.pump(const Duration(seconds: 10));
          expect(_bars, findsOneWidget);

          player.engine.send(const PipChanged(false));
          await settle(tester);
          expect(_note, findsNothing);
          expect(_bars, findsOneWidget);
          await player.hide(tester);
          expect(_bars, findsNothing);
        },
      );
    }

    playerTest(
      'one that the system has begun is the same',
      _iPhone,
      platform: TargetPlatform.iOS,
      (tester, player) async {
        await player.hide(tester);
        filmControls(tester).ui.locked.value = true;
        player.engine.send(const PipChanged(true));
        await settle(tester);
        expect(find.text(_elsewhere), findsOneWidget);
        expect(
          filmControls(tester).ui.kept.inSmallWindow,
          isFalse,
          reason: 'the page keeps the light that was swiped to',
        );
        // It stays locked: the page is still there to be touched by accident.
        expect(filmControls(tester).ui.locked.value, isTrue);
        filmControls(tester).ui.locked.value = false;
        await settle(tester);
        expect(_bars, findsOneWidget);
      },
    );

    playerTest(
      'the card of the next episode comes over it, and the film pauses from the '
      'page',
      () => WholePlayer(Seat.tablet, episode: firstEpisode),
      platform: TargetPlatform.iOS,
      (tester, player) async {
        player.engine.send(const PipChanged(true));
        await player.nearTheEnd(tester);
        expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
        expect(
          tester
              .getRect(find.byKey(PlayerKeys.upNextCard))
              .overlaps(tester.getRect(find.text(_elsewhere))),
          isFalse,
        );
        await tester.tap(find.bySemanticsLabel('Pause').first);
        await settle(tester);
        expect(told(player.engine), contains('pause'));
      },
    );

    playerTest(
      'the app that comes back to the front keeps it',
      _iPhone,
      platform: TargetPlatform.iOS,
      (tester, player) async {
        player.engine.send(const PipChanged(true));
        await settle(tester);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
        }
        await settle(tester);
        expect(player.view(tester).inPip, isTrue);
        expect(_note, findsOneWidget);
        player.engine.send(const PipChanged(false));
        await settle(tester);
        expect(_note, findsNothing);
      },
    );

    // Nothing in the port closes the window yet, so the page has no such button.
    // It comes with `PlayerController.leavePip`.
    playerTest(
      'the page offers to bring it back only where the engine can',
      _iPhone,
      platform: TargetPlatform.iOS,
      (tester, player) async {
        player.engine.send(const PipChanged(true));
        await settle(tester);
        expect(find.text(_bringBack), findsNothing);
      },
    );

    for (final language in ['en', 'hi', 'kn']) {
      testWidgets('its button brings it back, in $language', (tester) async {
        tester.view
          ..physicalSize = Seat.phone.window
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var asked = 0;
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FilmElsewhereNote(
              device: DeviceClass.phone,
              onBringBack: () => asked++,
            ),
          ),
        );
        await tester.pump();
        final l10n = await AppLocalizations.delegate.load(Locale(language));
        final button = find.bySemanticsLabel(l10n.playerBringPictureBack);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        expect(find.text(l10n.playerInPictureInPicture), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(button);
        expect(asked, 1);
        if (language != 'en') {
          expect(l10n.playerInPictureInPicture, isNot(_elsewhere));
          expect(l10n.playerBringPictureBack, isNot(_bringBack));
        }
      });
    }
  });
}
