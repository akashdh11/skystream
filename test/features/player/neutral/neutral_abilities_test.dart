/// What the player does with the abilities an engine names, and with what it
/// says beside its state: each is there with the ability, and not without it.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale, Offset, SizedBox, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfChip;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/screen/player_subtitles.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/played_film.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.m3u8', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.m3u8', source: 'B 1080p'),
];

final _first = Episode(
  name: 'The First',
  url: 'https://site.test/show/1.mp4',
  season: 1,
  episode: 1,
);
final _second = Episode(
  name: 'The Second',
  url: 'https://site.test/show/2.mp4',
  season: 1,
  episode: 2,
);
final _show = MultimediaItem(
  title: 'Show',
  url: 'https://site.test/show',
  posterUrl: 'https://site.test/poster.jpg',
  provider: 'Remote',
  contentType: MultimediaContentType.series,
  episodes: [_first, _second],
);

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;
  PlayerViewState view(WidgetTester tester) => session(tester).viewState.value;

  /// The calls that begin with [name], as `name:…`.
  List<String> calls(String name) => [
    for (final call in engine.calls)
      if (call == name || call.startsWith('$name:')) call,
  ];

  /// The engine, but for what [change] takes away or adds.
  void can(EngineCapabilities Function(EngineCapabilities all) change) =>
      engine.changeCapabilities(change(FakePlayerEngine.everything));

  Future<void> play(
    WidgetTester tester, {
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _two,
      settings: settings,
      overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
    );
    await firstFrame(tester, engine);
  }

  Future<void> playShow(
    WidgetTester tester,
    Episode episode, {
    PlayerSettings settings = const PlayerSettings(),
    RecordingWatchHistory? history,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      item: _show,
      episode: episode,
      videoUrl: episode.url,
      pushed: true,
      below: const Text('The title'),
      settings: settings,
      // The real one looks on the disk, which never answers in a test's time.
      overrides: [
        downloadServiceProvider.overrideWith(
          (ref) => GatedDownloads(ref)..gate.complete(),
        ),
        sourceCheckProvider.overrideWithValue(goneCheck),
        if (history != null) watchHistoryProvider.overrideWith(() => history),
      ],
    );
    await firstFrame(tester, engine);
  }

  group('the quality', () {
    TrackInfo video(String id, int? height, {int bitrate = 1}) => TrackInfo(
      ref: TrackRef(TrackType.video, id),
      label: '',
      height: height,
      bitrate: bitrate,
    );

    List<int> rows(WidgetTester tester) =>
        session(tester).panelData.value.qualityLadder;

    testWidgets(
      'comes from the tracks of an engine that lets the viewer choose, and a '
      'pick asks for one of them and opens nothing',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        expect(rows(tester), isEmpty);
        engine.setTracks([
          video('low', 480),
          video('mid', 720, bitrate: 2),
          video('mid-better', 720, bitrate: 3),
          video('sound-only', null),
          video('high', 1080),
        ]);
        await settle(tester);
        expect(rows(tester), [1080, 720, 480]);
        expect(calls('track'), isEmpty, reason: 'it begins with Auto');

        session(tester).pickQuality(720);
        await settle(tester);
        expect(calls('track'), ['track:video:mid-better']);
        expect(session(tester).panelData.value.qualityPick, 720);

        // The engine says what it switched to. That is no new pick.
        engine.setTracks([video('low', 480), video('mid-better', 720)]);
        await settle(tester);
        expect(calls('track'), hasLength(1));

        session(tester).pickQuality(null);
        await settle(tester);
        expect(calls('track').last, 'track:video:auto');
        expect(opens(engine), hasLength(1));
      },
    );

    testWidgets(
      'that was picked is asked for again on the next source, by its height',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        engine.setTracks([video('a1', 1080), video('a2', 720)]);
        await settle(tester);
        session(tester).pickQuality(720);
        await settle(tester);
        engine
          ..calls.clear()
          ..fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine), hasLength(1));
        expect(calls('track'), isEmpty);

        await firstFrame(tester, engine);
        // Its nearest below is what plays under that pick.
        engine.setTracks([video('b1', 1080), video('b2', 540)]);
        await settle(tester);
        expect(calls('track'), ['track:video:b2']);
      },
    );

    testWidgets(
      'that was picked is asked for again in the next episode',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        engine.setTracks([video('a1', 1080), video('a2', 720)]);
        await settle(tester);
        session(tester).pickQuality(720);
        await settle(tester);
        engine.calls.clear();
        session(tester).next();
        await settle(tester);
        expect(opens(engine).single, startsWith('open:${_second.url}'));

        await firstFrame(tester, engine);
        engine.setTracks([video('b1', 1080), video('b2', 720)]);
        await settle(tester);
        expect(calls('track'), ['track:video:b2']);
      },
    );

    testWidgets(
      'is not offered where the engine lets nobody choose',
      variant: texturePlatform,
      (tester) async {
        can((all) => all.copyWith(videoSelection: VideoSelection.none));
        await play(tester);
        engine.setTracks([video('a1', 1080), video('a2', 720)]);
        await settle(tester);
        expect(rows(tester), isEmpty);

        // Another route inside the engine can.
        can((all) => all);
        await settle(tester);
        expect(rows(tester), [1080, 720]);
      },
    );
  });

  group('picture-in-picture', () {
    testWidgets(
      "is the engine's own, and its button goes with the ability",
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        expect(view(tester).canEnterPip, isFalse, reason: 'a television');
        await tester.pumpWidget(const SizedBox());

        engine = FakePlayerEngine();
        await pumpPlayerOn(tester, engine, preloadedStreams: _two, isTv: false);
        await firstFrame(tester, engine);
        await revealPlayerControls(tester);
        await tester.tap(playerButton(PlayerStop.pip));
        await settle(tester);
        expect(calls('pip'), hasLength(1));
        expect(view(tester).inPip, isTrue);

        engine.send(const PipChanged(false));
        await settle(tester);
        expect(view(tester).inPip, isFalse);
        engine.send(const PipChanged(true));
        await settle(tester);
        expect(view(tester).inPip, isTrue, reason: 'the engine began it');
        engine.send(const PipChanged(false));
        await settle(tester);

        can((all) => all.copyWith(pip: false));
        await settle(tester);
        await revealPlayerControls(tester);
        expect(playerButton(PlayerStop.pip), findsNothing);
      },
    );

    testWidgets(
      'gives the rest of the screen its own light back',
      variant: texturePlatform,
      (tester) async {
        // Android's: the app itself is the small window.
        Future<void> inPip(WidgetTester tester, bool on) =>
            tester.binding.defaultBinaryMessenger.handlePlatformMessage(
              pipChannel.name,
              pipChannel.codec.encodeMethodCall(
                MethodCall('pipModeChanged', on),
              ),
              (_) {},
            );
        final light = <Object?>[];
        await pumpPlayerOn(tester, engine, preloadedStreams: _two, isTv: false);
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          PlayedFilm.deviceChannel,
          (call) async {
            if (call.method == 'getScreenBrightness') return 0.5;
            if (call.method == 'setScreenBrightness') {
              light.add(((call.arguments as Map)['level'] as num).toDouble());
            }
            if (call.method == 'resetScreenBrightness') light.add('the own');
            return null;
          },
        );
        await firstFrame(tester, engine);
        await inPip(tester, true);
        await settle(tester);
        await inPip(tester, false);
        await settle(tester);
        expect(light, isEmpty, reason: 'nobody has changed it');

        final size = tester.view.physicalSize / tester.view.devicePixelRatio;
        await tester.dragFrom(
          Offset(size.width / 5, size.height / 2),
          Offset(0, size.height / 5),
        );
        await settle(tester);
        final dark = light.last! as double;
        expect(dark, lessThan(0.5));

        await inPip(tester, true);
        await settle(tester);
        expect(light.last, 'the own');
        await inPip(tester, false);
        await settle(tester);
        expect(light.last, dark);
      },
    );
  });

  testWidgets(
    'the lines of a subtitle file keep clear of what is up at the lower edge, '
    'and of nothing else',
    variant: texturePlatform,
    (tester) async {
      double room() => tester
          .widget<PlayerSubtitles>(find.byType(PlayerSubtitles))
          .bottomInset;
      double above(Finder what) {
        final window = tester.view.physicalSize / tester.view.devicePixelRatio;
        return window.height - tester.getRect(what).top;
      }

      await pumpPlayerOn(tester, engine, preloadedStreams: _two, isTv: false);
      await firstFrame(tester, engine);
      await revealPlayerControls(tester);
      expect(room(), above(find.byKey(PlayerKeys.seekBar)));

      await tester.tap(playerButton(PlayerStop.options));
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      expect(room(), 0, reason: 'the bars are away for the panel');
      await tester.binding.handlePopRoute();
      await settle(tester);

      await revealPlayerControls(tester);
      await tester.tap(playerButton(PlayerStop.lock));
      await settle(tester);
      final chip = find.byKey(PlayerKeys.unlockChip);
      expect(chip, findsOneWidget);
      expect(room(), greaterThanOrEqualTo(above(chip)));
      expect(room(), lessThan(above(chip) + 24));
      await playFor(tester, const Duration(seconds: 5));
      expect(room(), 0, reason: 'the chip has gone');
    },
  );

  group('the bars offer', () {
    final dialog = find.byKey(PlayerKeys.sliderDialog);
    Finder preset(String label) => find.descendant(
      of: dialog,
      matching: find.widgetWithText(NfChip, label),
    );

    Future<void> press(WidgetTester tester, PlayerStop button) async {
      await revealPlayerControls(tester);
      await tester.tap(playerButton(button));
      await settle(tester);
    }

    testWidgets(
      'speeds as far as the engine goes, and none where it has only one',
      variant: texturePlatform,
      (tester) async {
        can((all) => all.copyWith(minRate: 0.5, maxRate: 2));
        await play(tester);
        await press(tester, PlayerStop.speed);
        expect(preset('0.5x'), findsOneWidget);
        expect(preset('2x'), findsOneWidget);
        expect(preset('3x'), findsNothing);

        can((all) => all.copyWith(minRate: 1, maxRate: 1));
        await settle(tester);
        expect(dialog, findsNothing, reason: 'there is nothing to choose now');
        expect(find.byType(PlayerScreen), findsOneWidget);
        await revealPlayerControls(tester);
        expect(playerButton(PlayerStop.speed), findsNothing);
      },
    );

    testWidgets(
      'a volume over 100 % where the engine has one, which on a television is '
      'all there is to choose',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        await press(tester, PlayerStop.volume);
        expect(preset('200%'), findsOneWidget);

        can((all) => all.copyWith(maxVolume: 1));
        await settle(tester);
        expect(dialog, findsNothing);
        await revealPlayerControls(tester);
        expect(playerButton(PlayerStop.volume), findsNothing);
        await tester.pumpWidget(const SizedBox());

        engine = FakePlayerEngine();
        can((all) => all.copyWith(maxVolume: 1));
        await pumpPlayerOn(tester, engine, preloadedStreams: _two, isTv: false);
        await firstFrame(tester, engine);
        await press(tester, PlayerStop.volume);
        expect(preset('100%'), findsOneWidget);
        expect(preset('200%'), findsNothing);
      },
    );

    testWidgets(
      'the picture sizes the engine has, and no button for a single one',
      variant: texturePlatform,
      (tester) async {
        can((all) => all.copyWith(videoFits: {VideoFit.fit, VideoFit.stretch}));
        await play(tester);
        await press(tester, PlayerStop.resize);
        expect(calls('fit').last, 'fit:stretch');
        await press(tester, PlayerStop.resize);
        expect(calls('fit').last, 'fit:fit');

        can((all) => all.copyWith(videoFits: {VideoFit.fit}));
        await settle(tester);
        await revealPlayerControls(tester);
        expect(playerButton(PlayerStop.resize), findsNothing);
      },
    );
  });

  group('a press on the media controls', () {
    testWidgets(
      'that the engine leaves to the app does what the button does',
      variant: texturePlatform,
      (tester) async {
        await playShow(
          tester,
          _first,
          settings: const PlayerSettings(seekDuration: 30),
        );
        await report(tester, engine, position: const Duration(minutes: 5));
        engine.calls.clear();

        engine.send(const RemoteCommand(RemoteAction.pause));
        await settle(tester);
        engine.send(const RemoteCommand(RemoteAction.play));
        await settle(tester);
        expect(engine.calls, ['pause', 'play']);

        engine.send(
          const RemoteCommand(
            RemoteAction.seekTo,
            position: Duration(minutes: 7),
          ),
        );
        await settle(tester);
        expect(calls('seek').last, 'seek:420000');
        engine.send(const RemoteCommand(RemoteAction.seekBackward));
        await settle(tester);
        expect(calls('seek').last, 'seek:390000', reason: "the viewer's step");
        engine.send(const RemoteCommand(RemoteAction.seekForward));
        await settle(tester);
        expect(calls('seek').last, 'seek:420000');

        engine.send(const RemoteCommand(RemoteAction.next));
        await settle(tester);
        await settle(tester);
        expect(opens(engine).last, startsWith('open:${_second.url}'));
        await firstFrame(tester, engine);
        engine.send(const RemoteCommand(RemoteAction.previous));
        await settle(tester);
        await settle(tester);
        expect(opens(engine).last, startsWith('open:${_first.url}'));
      },
    );

    testWidgets(
      'that the engine has carried out is only heard',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        engine.calls.clear();
        for (final action in RemoteAction.values) {
          if (action == RemoteAction.stop) continue;
          engine.send(RemoteCommand(action, handled: true));
        }
        await settle(tester);
        expect(engine.calls, isEmpty);
        expect(find.byType(PlayerScreen), findsOneWidget);
      },
    );

    testWidgets(
      'to stop, which the engine has carried out, leaves the player',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        engine.calls.clear();
        engine.send(const RemoteCommand(RemoteAction.stop, handled: true));
        await tester.pump();
        expect(engine.calls, isEmpty);
        await settle(tester);
        expect(find.byType(PlayerScreen), findsNothing);
        expect(find.text('The title'), findsOneWidget);
      },
    );

    testWidgets(
      'for a next episode that there is not ends nothing',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _second);
        engine.calls.clear();
        engine.send(const RemoteCommand(RemoteAction.next));
        await settle(tester);
        expect(engine.calls, isEmpty);
        expect(view(tester).ended, isNull);
      },
    );

    testWidgets(
      'to stop pauses at once and leaves, also behind a bare picture',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        await tester.pump(const Duration(seconds: 6));
        await settle(tester);
        expect(chromeShown(tester), isFalse);
        engine.calls.clear();
        engine.send(const RemoteCommand(RemoteAction.stop));
        await tester.pump();
        expect(engine.calls, ['pause']);
        await settle(tester);
        expect(find.byType(PlayerScreen), findsNothing);
      },
    );

    testWidgets(
      'to stop, twice before the page has gone, leaves the page below',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        for (var i = 0; i < 2; i++) {
          engine.send(const RemoteCommand(RemoteAction.stop));
          await tester.idle();
        }
        await settle(tester);
        expect(find.byType(PlayerScreen), findsNothing);
        expect(find.text('The title'), findsOneWidget);
      },
    );

    testWidgets(
      'does nothing any more once the player is on its way out',
      variant: texturePlatform,
      (tester) async {
        final history = RecordingWatchHistory(engine.calls);
        await playShow(tester, _second, history: history);
        await tester.pump(const Duration(seconds: 6));
        await settle(tester);
        expect(chromeShown(tester), isFalse);
        await sendBack(tester);
        expect(find.byType(PlayerScreen), findsOneWidget);
        history.writes.clear();
        engine.calls.clear();
        for (final action in RemoteAction.values) {
          engine.send(RemoteCommand(action));
        }
        await tester.idle();
        await tester.pump();
        await session(tester).previous();
        expect(told(engine), isEmpty);
        expect(history.writes, isEmpty);
        await settle(tester);
        expect(find.byType(PlayerScreen), findsNothing);
      },
    );

    /// Until nothing is left to try.
    Future<void> failForGood(WidgetTester tester) async {
      for (var i = 0; i < 6 && view(tester).stage != PlayerStage.failed; i++) {
        engine.fail(FailureKind.source);
        await settle(tester);
      }
      expect(view(tester).stage, PlayerStage.failed);
    }

    testWidgets(
      'for Play is Retry on the failed screen',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        await failForGood(tester);
        engine.calls.clear();
        engine.send(const RemoteCommand(RemoteAction.play));
        await settle(tester);
        await settle(tester);
        expect(opens(engine), hasLength(1));
        expect(opens(engine).last, startsWith('open:${_first.url}'));
        await firstFrame(tester, engine);
        expect(view(tester).stage, PlayerStage.playing);
        expect(view(tester).failure, isNull);
        expect(find.text(l10n.retry), findsNothing);
      },
    );

    testWidgets(
      'for the next episode starts it from the failed screen, as Retry does',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        await failForGood(tester);
        final ready = Completer<void>();
        engine
          ..onConfigure = (() => ready.future)
          ..send(const RemoteCommand(RemoteAction.next));
        await settle(tester);
        expect(view(tester).stage, PlayerStage.resolving);
        expect(view(tester).failure, isNull);
        expect(find.text(l10n.playerStartupTryAgain), findsNothing);
        ready.complete();
        await settle(tester);
        expect(opens(engine).last, startsWith('open:${_second.url}'));
      },
    );
  });

  group('what the media controls show', () {
    testWidgets(
      'is there with the first open and follows the episode',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        expect(
          engine.calls.indexOf('metadata:Show'),
          lessThan(engine.calls.indexWhere((call) => call.startsWith('open:'))),
        );
        expect(
          engine.lastMetadata,
          MediaMetadata(
            title: 'Show',
            subtitle: 'S1 E1 · The First',
            artwork: Uri.parse('https://site.test/poster.jpg'),
            hasNext: true,
          ),
        );
        expect(calls('metadata'), hasLength(1), reason: 'only when it changes');

        session(tester).next();
        await settle(tester);
        await firstFrame(tester, engine);
        expect(engine.lastMetadata?.subtitle, 'S1 E2 · The Second');
        expect(engine.lastMetadata?.hasNext, isFalse);
        expect(engine.lastMetadata?.hasPrevious, isTrue);
      },
    );

    testWidgets(
      'is not told to an engine that has none, until it has',
      variant: texturePlatform,
      (tester) async {
        can((all) => all.copyWith(mediaSession: false));
        await play(tester);
        expect(calls('metadata'), isEmpty);
        can((all) => all);
        await settle(tester);
        expect(calls('metadata'), ['metadata:Channel One']);
      },
    );
  });

  group('subtitle files', () {
    final link = StreamResult(
      url: 'https://a.test/film.mp4',
      source: 'A 1080p',
      subtitles: [SubtitleFile(url: 'https://a.test/en.srt', label: 'English')],
    );
    const mirror = StreamResult(
      url: 'https://b.test/film.mp4',
      source: 'B 1080p',
    );
    final file = Uri.parse('file:///home/film.srt');

    TrackInfo text(String id, String label, {bool external = false}) =>
        TrackInfo(
          ref: TrackRef(TrackType.text, id),
          label: label,
          flags: {if (external) TrackFlag.external},
        );

    List<String> inSource() => [
      for (final file in engine.lastSource!.subtitles) '${file.uri}',
    ];

    Future<void> playLink(WidgetTester tester) async {
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: [link, mirror],
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      );
      await firstFrame(tester, engine);
    }

    testWidgets(
      'of the link are listed once: by the engine that reads them, or by the '
      'app',
      variant: texturePlatform,
      (tester) async {
        await playLink(tester);
        expect(inSource(), ['https://a.test/en.srt']);
        expect(session(tester).tracks.sideCars.tracks, isEmpty);
        await tester.pumpWidget(const SizedBox());

        engine = FakePlayerEngine();
        can((all) => all.copyWith(externalSubtitles: false));
        await playLink(tester);
        expect(session(tester).tracks.sideCars.tracks, hasLength(1));
      },
    );

    testWidgets(
      "of the viewer go along to the next source, on if they were, and not to "
      'the next episode',
      variant: texturePlatform,
      (tester) async {
        await playLink(tester);
        final taken = await session(tester).trackActions
            .addSubtitleFile(file, label: 'film.srt');
        await settle(tester);
        expect(taken, isTrue);
        expect(calls('subtitle'), ['subtitle:$file']);

        engine
          ..calls.clear()
          ..fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine), hasLength(1));
        expect(inSource(), ['$file']);
        expect(calls('subtitle'), isEmpty, reason: 'it came with the open');
        await firstFrame(tester, engine);
        engine.setTracks([
          const TrackInfo(
            ref: TrackRef(TrackType.audio, 'sound'),
            label: 'English',
            selected: true,
          ),
          text('in', 'Track 1'),
          text('out', 'film.srt', external: true),
        ]);
        await settle(tester);
        expect(calls('track:text'), ['track:text:out']);
        await tester.pumpWidget(const SizedBox());

        engine = FakePlayerEngine();
        await playShow(tester, _first);
        await session(tester).trackActions
            .addSubtitleFile(file, label: 'film.srt');
        session(tester).next();
        await settle(tester);
        expect(opens(engine).last, startsWith('open:${_second.url}'));
        expect(inSource(), isEmpty);
      },
    );

    testWidgets(
      'that the engine takes only when the next episode has begun stay behind',
      variant: texturePlatform,
      (tester) async {
        await playShow(tester, _first);
        final keep = session(tester).tracks.addingFile();
        session(tester).next();
        await settle(tester);
        keep(ExternalSubtitle(uri: file), track: null, isPicked: true);
        expect(session(tester).tracks.addedFiles, isEmpty);
      },
    );

    testWidgets(
      'that the engine cannot read are not kept',
      variant: texturePlatform,
      (tester) async {
        await playLink(tester);
        engine.canReadSubtitles = false;
        final taken = await session(tester).trackActions
            .addSubtitleFile(file, label: 'film.srt');
        expect(taken, isFalse);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(inSource(), isEmpty);
      },
    );
  });

  group('the delay rows of the panel', () {
    testWidgets(
      'are there where the engine can delay what is on',
      variant: texturePlatform,
      (tester) async {
        TrackInfo subtitle({bool external = false}) => TrackInfo(
          ref: const TrackRef(TrackType.text, 't'),
          label: 'English',
          flags: {if (external) TrackFlag.external},
          selected: true,
        );
        can((all) => all.copyWith(embeddedSubtitleDelay: false));
        await play(tester);
        engine.setTracks([subtitle()]);
        await settle(tester);
        await revealPlayerControls(tester);
        await tester.tap(playerButton(PlayerStop.options));
        await settle(tester);
        await tester.tap(find.text(l10n.subtitles));
        await settle(tester);
        expect(panelText(l10n.off), findsOneWidget);
        expect(find.text(l10n.subtitleDelay), findsNothing);
        engine.setTracks([subtitle(external: true)]);
        await settle(tester);
        expect(find.text(l10n.subtitleDelay), findsOneWidget);

        can((all) => all.copyWith(subtitleDelay: false));
        await settle(tester);
        expect(find.text(l10n.subtitleDelay), findsNothing);
      },
    );
  });

  group('subtitles inside the media', () {
    TextCue line(String text) => TextCue([CueSpan(text)]);

    testWidgets(
      'are drawn by the app where the engine only says them',
      variant: texturePlatform,
      (tester) async {
        can((all) => all.copyWith(rendersTextSubtitles: false));
        await play(tester);
        engine.send(CuesChanged([line('Hello')]));
        await settle(tester);
        expect(find.text('Hello', findRichText: true), findsWidgets);
        engine.send(CuesChanged([line('there')]));
        await settle(tester);
        expect(find.text('Hello', findRichText: true), findsNothing);
        expect(find.text('there', findRichText: true), findsWidgets);
        engine.send(const CuesChanged([]));
        await settle(tester);
        expect(find.text('there', findRichText: true), findsNothing);

        // The line that was up when its source went goes with it.
        engine.send(CuesChanged([line('Hello')]));
        await settle(tester);
        engine.fail(FailureKind.source);
        await settle(tester);
        await firstFrame(tester, engine);
        expect(find.text('Hello', findRichText: true), findsNothing);
        expect(calls('insets'), isEmpty);
      },
    );

    testWidgets(
      "keep the file's own colour and underline, and not in the outline",
      variant: texturePlatform,
      (tester) async {
        can((all) => all.copyWith(rendersTextSubtitles: false));
        await play(
          tester,
          settings: const PlayerSettings(subtitleOutline: SubtitleOutline.thin),
        );
        engine.send(
          const CuesChanged([
            TextCue([
              CueSpan('red', textArgb: 0xFFFF0000, underline: true),
              CueSpan(' plain'),
            ]),
          ]),
        );
        await settle(tester);
        final drawn = [
          for (final text in tester.widgetList<Text>(
            find.text('red plain', findRichText: true).hitTestable(),
          ))
            text,
        ];
        expect(drawn, isEmpty, reason: 'nothing of it takes a touch');
        final spans = [
          for (final text in tester.widgetList<Text>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Text &&
                  widget.textSpan?.toPlainText() == 'red plain',
            ),
          ))
            text.textSpan!,
        ];
        expect(spans, hasLength(2), reason: 'the outline and the line');
        Color? colourOf(int copy) {
          Color? found;
          spans[copy].visitChildren((span) {
            if (span.toPlainText() == 'red') found = span.style?.color;
            return true;
          });
          return found;
        }

        expect(colourOf(0), isNull);
        expect(colourOf(1), const Color(0xFFFF0000));
      },
    );

    testWidgets(
      'are lifted over the controls by an engine that draws them',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        // The bars come up over a new picture, and go by themselves.
        expect(chromeShown(tester), isTrue);
        final up = double.parse(calls('insets').last.split(':').last);
        expect(up, greaterThan(0));
        expect(up, lessThan(0.6));
        await tester.pump(const Duration(seconds: 6));
        await settle(tester);
        expect(chromeShown(tester), isFalse);
        expect(calls('insets').last, 'insets:0.0');
      },
    );
  });

  testWidgets(
    'the decoder an engine chose is in the log',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      engine.send(
        const DecoderSelected(
          type: TrackType.video,
          name: 'c2.android.hevc.decoder',
          hardware: false,
        ),
      );
      await settle(tester);
      final said = QoeLog.latest!.events.singleWhere(
        (event) => event.kind == QoeEventKind.decoder,
      );
      expect(said.fields, {
        'kind': 'video',
        'name': 'c2.android.hevc.decoder',
        'hardware': false,
      });
    },
  );
}
