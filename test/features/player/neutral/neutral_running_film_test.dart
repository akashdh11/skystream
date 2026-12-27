/// The film as those outside the player read and steer it: the phone as a
/// remote, and people who watch together, who hold it.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/engine_choices.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _minute = Duration(minutes: 1);

StreamResult _link(String name) => StreamResult(
  url: 'https://cdn.test/$name',
  source: '1080p',
  quality: 1080,
  providerName: 'Alpha',
);

final _show = MultimediaItem(
  title: 'Show',
  url: 'https://site.test/show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: [
    for (var number = 1; number <= 3; number++)
      Episode(
        name: 'Ep $number',
        url: 'https://site.test/show/$number',
        season: 1,
        episode: number,
      ),
  ],
);

/// Every episode was left in its middle.
class _LeftInMiddle extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => (
    positionMs: (_minute * 40).inMilliseconds,
    durationMs: filmLength.inMilliseconds,
    updatedAtMs: 0,
  );
}

/// Has the one link of each episode, once [wait] is over.
class _Plugin extends SkyStreamProvider {
  Future<void>? wait;

  @override
  String get name => 'Alpha';
  @override
  String get packageName => 'test.alpha';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async {
    await wait;
    return [_link('${url.split('/').last}.mkv')];
  }
}

/// Notes what it is asked, and says no to what [refuses] says.
final class _Holder implements FilmHolder {
  _Holder({bool Function(ViewerAct act)? refuses})
    : refuses = refuses ?? ((_) => false);

  bool Function(ViewerAct act) refuses;
  final asked = <String>[];

  @override
  bool may(ViewerAct act) {
    asked.add(switch (act) {
      PlayAct() => 'play',
      PauseAct() => 'pause',
      JumpAct(:final place) => 'jump ${place.inMilliseconds}',
      EpisodeAct(:final episode, :final isByItself) =>
        'episode ${episode.episode}${isByItself ? ' by itself' : ''}',
    });
    return !refuses(act);
  }
}

void main() {
  late FakePlayerEngine engine;
  late _Plugin plugin;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    plugin = _Plugin();
  });
  tearDown(removeEngineMocks);

  RunningFilms films(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(PlayerScreen)))
          .read(runningFilmProvider);

  RunningFilm film(WidgetTester tester) => films(tester).value!;

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;

  /// The first episode of the show, with its one link, or asked of the plugin.
  Future<void> open(
    WidgetTester tester, {
    LaunchStart? start,
    bool isAsked = false,
    bool isTv = true,
    bool pushed = false,
    Widget? below,
    bool isHeardUnseen = false,
    void Function(RunningFilm film)? onCome,
  }) => pumpPlayerOn(
    tester,
    engine,
    isTv: isTv,
    pushed: pushed,
    below: below,
    item: _show,
    episode: _show.episodes!.first,
    videoUrl: _show.episodes!.first.url,
    start: start,
    preloadedStreams: isAsked ? null : [_link('1.mkv')],
    overrides: [
      activeProviderProvider.overrideWithValue(plugin),
      historyRepositoryProvider.overrideWithValue(_LeftInMiddle()),
      sourceCheckProvider.overrideWithValue(answeringCheck),
      if (isHeardUnseen)
        engineChoicesProvider.overrideWithValue(
          const EngineChoices(backgroundAudio: true),
        ),
      if (onCome != null)
        runningFilmProvider.overrideWith((ref) {
          final films = RunningFilms();
          films.addListener(() {
            if (films.value case final film?) onCome(film);
          });
          ref.onDispose(films.dispose);
          return films;
        }),
    ],
  );

  Future<void> play(WidgetTester tester, {LaunchStart? start}) async {
    await open(tester, start: start ?? const LaunchStart(Duration.zero));
    await firstFrame(tester, engine);
    engine.calls.clear();
  }

  /// What it was told since, but for what follows the bars.
  List<String> done() => [
    for (final call in told(engine))
      if (RegExp('^(play|pause|seek|rate|open|volume)').hasMatch(call)) call,
  ];

  group('What is read', () {
    testWidgets('It is there from the first frame, and goes with the page', (
      tester,
    ) async {
      final asks = Completer<void>();
      plugin.wait = asks.future;
      await open(tester, isAsked: true, pushed: true);
      final running = films(tester);
      final it = running.value!;
      expect(it.pace.value.stage, FilmStage.loading);
      expect(it.pace.value.plays, isTrue);
      expect(it.now.value.item.title, 'Show');
      expect(it.now.value.episode?.episode, 1);
      expect(it.now.value.hasNext, isTrue);
      expect(it.now.value.hasPrevious, isFalse);

      asks.complete();
      await settle(tester);
      await firstFrame(tester, engine);
      expect(it.pace.value.stage, FilmStage.ready);
      expect(it.pace.value.isMoving, isTrue);
      expect(it.now.value.length, filmLength);

      it.leave();
      await settle(tester);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(running.value, isNull);
      expect(it.place, isNotNull);
      it.pause();
    });

    testWidgets('With a panel up both go', (tester) async {
      await open(tester, pushed: true, below: const Text('The title'));
      await firstFrame(tester, engine);
      final running = films(tester);
      filmControls(tester).press(PlayerStop.options);
      await settle(tester);
      final page = ModalRoute.of(tester.element(find.byType(PlayerScreen)))!;
      expect(page.isCurrent, isFalse, reason: 'the panel is over it');

      running.value!.leave();
      await settle(tester);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(running.value, isNull);
      expect(find.text('The title'), findsOneWidget);
    });

    testWidgets('Asked twice, it takes nothing below it', (tester) async {
      await open(tester, pushed: true, below: const Text('The title'));
      await firstFrame(tester, engine);
      final it = film(tester);
      it.leave();
      await tester.pump();
      expect(find.byType(PlayerScreen), findsOneWidget, reason: 'on its way');
      it.leave();
      await settle(tester);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.text('The title'), findsOneWidget);
    });

    testWidgets('Its pace tells of a change, and not of time going by', (
      tester,
    ) async {
      await play(tester);
      final told = <FilmPace>[];
      final pace = film(tester).pace;
      void hear() => told.add(pace.value);
      pace.addListener(hear);
      addTearDown(() => pace.removeListener(hear));

      await playFor(tester, const Duration(seconds: 5));
      expect(told, isEmpty);
      expect(film(tester).place, greaterThan(const Duration(seconds: 6)));

      film(tester).pause();
      await settle(tester);
      expect(told, hasLength(1));
      expect(told.single.plays, isFalse);
      expect(told.single.stage, FilmStage.ready);
    });

    testWidgets('A stall and another try are loading, and nobody has paused', (
      tester,
    ) async {
      await play(tester);
      final pace = film(tester).pace;
      await report(tester, engine, state: PlaybackState.buffering);
      expect(pace.value.stage, FilmStage.ready, reason: 'Too short to tell.');
      expect(pace.value.isMoving, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(pace.value.stage, FilmStage.loading);
      expect(pace.value.plays, isTrue);

      engine.fail(FailureKind.network);
      await settle(tester);
      expect(pace.value.stage, FilmStage.loading);
      expect(pace.value.plays, isTrue);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(opens(engine), hasLength(1));
      expect(pace.value.stage, FilmStage.loading);
      expect(pace.value.plays, isTrue);
      await firstFrame(tester, engine);
      expect(pace.value.stage, FilmStage.ready);
    });

    testWidgets('What an engine stops as the app goes away is no pause', (
      tester,
    ) async {
      await play(tester);
      final pace = film(tester).pace;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      engine.putDown();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(pace.value.plays, isTrue);
      expect(pace.value.playsUnseen, isFalse);
      expect(pace.value.stage, FilmStage.loading);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      engine.takeUp();
      await settle(tester);
    });

    testWidgets('It plays on unseen in a small window, and tells of it', (
      tester,
    ) async {
      await play(tester);
      final pace = film(tester).pace;
      bool? told;
      void look() => told = pace.value.playsUnseen;
      pace.addListener(look);
      engine.send(const PipChanged(true));
      await settle(tester);
      expect(told, isTrue);
      engine.send(const PipChanged(false));
      await settle(tester);
      expect(told, isFalse);
      pace.removeListener(look);
    });

    testWidgets('And as sound alone, where the viewer has set that', (
      tester,
    ) async {
      await open(tester, isHeardUnseen: true);
      await firstFrame(tester, engine);
      expect(film(tester).pace.value.playsUnseen, isTrue);
    });

    testWidgets(
      'Nor one that comes just before it is gone, and one that stands '
      'under what lies over the film is',
      (tester) async {
        await play(tester);
        final pace = film(tester).pace;
        final told = <(FilmStage, bool)>[];
        void look() => told.add((pace.value.stage, pace.value.plays));
        pace.addListener(look);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        engine.emit(engine.current.copyWith(paused: true));
        await tester.pump(const Duration(milliseconds: 500));
        expect(told.last, (FilmStage.loading, true));
        await tester.pump(const Duration(milliseconds: 600));
        expect(told.last, (FilmStage.ready, false));
        expect(told.where((it) => !it.$2), hasLength(1));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await settle(tester);
        expect(pace.value.plays, isFalse);
        pace.removeListener(look);
      },
    );

    testWidgets('The tracks by their names, and what is on', (tester) async {
      await play(tester);
      engine.setTracks([
        const TrackInfo(
          ref: TrackRef(TrackType.audio, 'a1'),
          label: 'English',
          language: 'en',
          selected: true,
        ),
        const TrackInfo(
          ref: TrackRef(TrackType.audio, 'a2'),
          label: 'German',
          language: 'de',
        ),
        const TrackInfo(
          ref: TrackRef(TrackType.text, 't1'),
          label: 'English',
          language: 'en',
        ),
      ]);
      await tester.pump();
      final tracks = film(tester).tracks.value;
      expect(tracks.audio.map((track) => (track.id, track.isOn)), [
        ('a1', true),
        ('a2', false),
      ]);
      expect(tracks.audio.first.name, contains('English'));
      expect(tracks.subtitles.single.isOn, isFalse);

      film(tester)
        ..chooseAudio(tracks.audio.last)
        ..chooseSubtitle(tracks.subtitles.single);
      await tester.pump();
      expect(engine.calls.join(' '), allOf(contains('a2'), contains('t1')));
    });
  });

  group('What the remote does', () {
    testWidgets('It is a press like the viewer\u2019s own', (tester) async {
      await play(tester);
      final it = film(tester);
      it.togglePlay();
      await settle(tester);
      expect(done(), ['pause']);
      it.togglePlay();
      await settle(tester);
      expect(done().last, 'play');

      it
        ..jumpBy(const Duration(seconds: 10))
        ..jumpBy(const Duration(seconds: 10));
      await settle(tester);
      expect(done().last, startsWith('seek:21500'));
      expect(await it.jumpTo(_minute * 5), isTrue);
      expect(done().last, 'seek:300000');
    });

    testWidgets('A pause while nothing is open yet counts', (tester) async {
      final asks = Completer<void>();
      plugin.wait = asks.future;
      await open(tester, isAsked: true);
      film(tester).pause();
      expect(film(tester).pace.value.plays, isFalse);
      asks.complete();
      await settle(tester);
      expect(opens(engine).single, endsWith(':paused'));
    });

    testWidgets('The volume is the one that the viewer sees', (tester) async {
      await open(tester, isTv: false);
      await firstFrame(tester, engine);
      final it = film(tester);
      expect(it.volume.value, filmControls(tester).volume);
      it.setVolume(150);
      await tester.pump();
      expect(it.volume.value.level, filmControls(tester).volume.level);
    });

    testWidgets('Once it is over, Play begins it anew', (tester) async {
      await play(tester);
      await report(tester, engine, position: filmLength);
      session(tester).declineUpNext();
      engine.end();
      await settle(tester);
      expect(film(tester).pace.value.stage, FilmStage.ended);
      engine.calls.clear();
      film(tester).play();
      await settle(tester);
      expect(opens(engine).single, contains('1.mkv@0'));
    });
  });

  group('Where it begins', () {
    testWidgets('At the place that was named, paused, and nothing is offered', (
      tester,
    ) async {
      await open(tester, start: LaunchStart(_minute * 10, isPaused: true));
      expect(opens(engine).single, 'open:https://cdn.test/1.mkv@600000:paused');
      expect(film(tester).pace.value.plays, isFalse);
      expect(film(tester).place, _minute * 10);
      await report(tester, engine, paused: true, position: _minute * 10);
      await settle(tester);
      expect(session(tester).viewState.value.resumeHint, isNull);
      expect(film(tester).pace.value.stage, FilmStage.ready);
    });

    testWidgets('At its start, though it was left in its middle', (
      tester,
    ) async {
      await open(tester, start: const LaunchStart(Duration.zero));
      expect(opens(engine).single, 'open:https://cdn.test/1.mkv@0');
    });

    testWidgets('A jump before there is a source is where it opens', (
      tester,
    ) async {
      final asks = Completer<void>();
      plugin.wait = asks.future;
      await open(tester, isAsked: true);
      expect(await film(tester).jumpTo(_minute * 7), isTrue);
      expect(film(tester).place, _minute * 7);
      asks.complete();
      await settle(tester);
      expect(opens(engine).single, 'open:https://cdn.test/1.mkv@420000');
    });

    testWidgets(
      'Whoever holds it as it comes says where it opens, though it was '
      'left in its middle and the source is there',
      (tester) async {
        await open(
          tester,
          onCome: (film) => unawaited(film.hold(_Holder()).jumpTo(_minute * 7)),
        );
        expect(opens(engine).single, 'open:https://cdn.test/1.mkv@420000');
        await firstFrame(tester, engine);
        expect(opens(engine), hasLength(1));
        expect(told(engine).where((it) => it.startsWith('seek')), isEmpty);
      },
    );

    testWidgets('One before the first picture goes there with it', (
      tester,
    ) async {
      await open(tester, start: const LaunchStart(Duration.zero));
      engine.calls.clear();
      expect(await film(tester).jumpTo(_minute * 7), isTrue);
      expect(done(), isEmpty);
      await firstFrame(tester, engine);
      expect(done(), ['seek:420000']);
    });
  });

  group('While somebody holds it', () {
    late _Holder holder;
    late FilmHold hold;

    Future<void> held(
      WidgetTester tester, {
      bool Function(ViewerAct act)? refuses,
    }) async {
      await play(tester);
      holder = _Holder(refuses: refuses);
      hold = film(tester).hold(holder);
      await tester.pump();
    }

    testWidgets('They are asked first, whatever the way', (tester) async {
      await held(tester, refuses: (_) => true);
      final it = film(tester)
        ..pause()
        ..next();
      filmControls(tester).commands.togglePlay();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump(const Duration(seconds: 1));
      expect(await it.jumpTo(_minute), isFalse);
      engine.send(const RemoteCommand(RemoteAction.pause));
      await tester.pump();
      unawaited(session(tester).pickEpisode(_show.episodes!.last));
      await settle(tester);
      expect(holder.asked, [
        'pause',
        'episode 2',
        'pause',
        // One jump, where the two steps have ended.
        'jump 21500',
        'jump 60000',
        'pause',
        'episode 3',
      ]);
      expect(done(), isEmpty);
    });

    testWidgets('What they agree to happens', (tester) async {
      await held(tester);
      final it = film(tester)..pause();
      await settle(tester);
      expect(await it.jumpTo(_minute), isTrue);
      expect(done(), ['pause', 'seek:60000']);
    });

    testWidgets('What the system\u2019s controls have done is undone', (
      tester,
    ) async {
      await held(tester, refuses: (_) => true);
      unawaited(engine.pause());
      await tester.pump();
      await tester.pump();
      engine.calls.clear();
      engine.send(const RemoteCommand(RemoteAction.pause, handled: true));
      await settle(tester);
      expect(done(), ['play']);

      engine.calls.clear();
      await report(tester, engine, position: _minute * 30);
      engine.send(
        RemoteCommand(
          RemoteAction.seekTo,
          position: _minute * 30,
          handled: true,
        ),
      );
      await settle(tester);
      expect(holder.asked, ['pause', 'jump 1800000']);
      final back = done().single;
      expect(int.parse(back.split(':')[1]), lessThan(5000), reason: back);
    });

    testWidgets('Nobody is asked about what they do themselves', (
      tester,
    ) async {
      await held(tester, refuses: (_) => true);
      hold
        ..pause()
        ..play();
      expect(await hold.jumpTo(_minute), isTrue);
      await settle(tester);
      expect(holder.asked, isEmpty);
      expect(done(), ['pause', 'play', 'seek:60000']);
    });

    testWidgets('A wait for the others looks like no pause', (tester) async {
      final wakelock = FakeWakelock.install();
      await held(tester);
      await playFor(tester, const Duration(seconds: 5));
      expect(chromeShown(tester), isFalse);

      hold.pause(isWait: true);
      await settle(tester);
      expect(engine.current.paused, isTrue);
      expect(chromeShown(tester), isFalse);
      expect(filmControls(tester).bar.value.$1.playing, isTrue);
      expect(filmControls(tester).bar.value.$1.paused, isFalse);
      expect(wakelock.held, isTrue);

      // So the button pauses, now for everybody.
      filmControls(tester).commands.togglePlay();
      await settle(tester);
      expect(holder.asked, ['pause']);
      expect(chromeShown(tester), isTrue);
      expect(wakelock.held, isFalse);
      expect(filmControls(tester).bar.value.$1.playing, isFalse);

      // The remote's as well, and then the others are waited for once more.
      hold.pause(isWait: true);
      await settle(tester);
      expect(filmControls(tester).bar.value.$1.playing, isTrue);
      film(tester).togglePlay();
      await settle(tester);
      expect(holder.asked, ['pause', 'pause']);
      expect(filmControls(tester).bar.value.$1.playing, isFalse);
    });

    testWidgets('Somebody else pauses during the wait, or it ends', (
      tester,
    ) async {
      await held(tester);
      await playFor(tester, const Duration(seconds: 5));
      hold.pause(isWait: true);
      await settle(tester);
      expect(chromeShown(tester), isFalse);
      hold.pause();
      await settle(tester);
      expect(chromeShown(tester), isTrue, reason: 'it is paused now');

      hold.play();
      await playFor(tester, const Duration(seconds: 5));
      expect(chromeShown(tester), isFalse);
      // Headphones out, say: that is no wait of the party's.
      hold
        ..pause(isWait: true)
        ..play();
      await playFor(tester, const Duration(seconds: 1));
      unawaited(engine.pause());
      await settle(tester);
      expect(chromeShown(tester), isTrue);

      // Whoever leaves the party meanwhile has a film that stands.
      hold.play();
      await playFor(tester, const Duration(seconds: 5));
      hold.pause(isWait: true);
      await settle(tester);
      expect(chromeShown(tester), isFalse);
      hold.letGo();
      await settle(tester);
      expect(chromeShown(tester), isTrue);
    });

    testWidgets('A nudge moves the film and shows nowhere', (tester) async {
      await held(tester);
      hold.nudge(1.05);
      await tester.pump();
      expect(done(), ['rate:1.05']);
      expect(engine.current.clock.rate, 1.05);
      expect(film(tester).pace.value.rate, 1);
      expect(playerHooks(tester).debugPlayback.value.rate, 1);

      hold.nudge(3);
      await tester.pump();
      expect(done().last, 'rate:1.08');
      hold.letGo();
      await tester.pump();
      expect(done().last, 'rate:1.0');
      expect(film(tester).pace.value.rate, 1);
      hold.nudge(1.05);
      hold.pause();
      await tester.pump();
      expect(done().last, 'rate:1.0', reason: 'It is theirs no more.');
    });

    testWidgets('It runs at its own speed, and there is none to choose', (
      tester,
    ) async {
      await play(tester);
      unawaited(playerHooks(tester).debugPlayback.setRate(1.5));
      await tester.pump();
      expect(barButton(tester, PlayerStop.speed), isNotNull);
      final hold = film(tester).hold(_Holder());
      await settle(tester);
      expect(done().last, 'rate:1.0');
      expect(barButton(tester, PlayerStop.speed), isNull);
      expect(filmControls(tester).input.hold.start(), isFalse);
      hold.letGo();
      await settle(tester);
      expect(barButton(tester, PlayerStop.speed), isNotNull);
    });

    testWidgets('No episode is offered, and none begins by itself', (
      tester,
    ) async {
      await held(tester, refuses: (_) => true);
      await report(
        tester,
        engine,
        position: filmLength - const Duration(seconds: 5),
      );
      await settle(tester);
      expect(session(tester).viewState.value.upNext, isNull);
      await report(tester, engine, position: filmLength);
      engine.end();
      await settle(tester);
      expect(holder.asked, ['episode 2 by itself']);
      expect(opens(engine), isEmpty);
      expect(film(tester).pace.value.stage, FilmStage.ended);
      expect(session(tester).viewState.value.ended, EndedKind.declinedNext);

      hold.playEpisode(_show.episodes![1], at: _minute, isPaused: true);
      await settle(tester);
      expect(opens(engine).single, 'open:https://cdn.test/2.mkv@60000:paused');
      expect(film(tester).now.value.episode?.episode, 2);
      expect(film(tester).pace.value.stage, FilmStage.loading);
      expect(film(tester).pace.value.plays, isFalse);
    });

    testWidgets('An episode they agree to begins at its start', (tester) async {
      await held(tester);
      film(tester).next();
      await settle(tester);
      expect(holder.asked, ['episode 2']);
      expect(opens(engine).single, 'open:https://cdn.test/2.mkv@0');
      await firstFrame(tester, engine);
      expect(session(tester).viewState.value.resumeHint, isNull);
    });
  });
}
