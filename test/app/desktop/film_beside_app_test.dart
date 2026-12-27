/// The whole player on an engine that shows the film in a window of its own,
/// with the app's window beside it: whichever way the film goes, one of the two
/// is in front of the viewer, and what the app does for the film goes on behind
/// it.
// The player's own provider is given by its page.
// ignore_for_file: riverpod_lint/provider_dependencies
library;

import 'dart:async';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;
import 'package:nightfall/nightfall.dart' show NfSpinner, NfToast;
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StreamResult;
import 'package:sky_data/sky_data.dart'
    show EpisodeWatchStore, HistoryStore, Preferences;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_mpv/osd.dart'
    show OsdBox, OsdScene, OsdText, OsdTextMeasurer;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/app/desktop/app_binding.dart';
import 'package:skystream/app/desktop/player_window_guard.dart';
import 'package:skystream/app/shell/desktop_platform.dart'
    show debugWaylandSession;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/library/presentation/history_provider.dart'
    show watchHistoryProvider;
import 'package:skystream/features/player/application/film_window.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart'
    show OsdLayer;
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/osd/window_corner.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/screen/player_subtitles.dart'
    show PlayerSubtitles;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/player/support/neutral_player_harness.dart';
import '../../features/player/support/osd_scene_painter.dart' show partsOf;
import '../../features/player/support/player_finders.dart';
import '../../features/player/support/stand_in_host_checks.dart';
import '../../features/player/vlc_screen_harness.dart';
import '../../support/fake_watch_tracker.dart';
import '../../support/memory_preferences.dart';
import '../../support/player_settings_store.dart';
import '../support/fake_window_manager.dart';
import '../support/test_preferences.dart';

/// An extension whose links come when the test gives them.
class _Plugin extends SkyStreamProvider {
  final asks = <Completer<List<StreamResult>>>[];

  @override
  String get name => 'Nimbus';
  @override
  String get packageName => 'test.nimbus';
  @override
  String? get checkSource => 'js:nimbus';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => (asks..add(Completer())).last.future;
}

final class _PickedFile extends PlatformFile {
  @override
  final uri = Uri.file('/films/harbour.srt');
  @override
  String get name => 'harbour.srt';

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The system's dialog to choose a file, which stays until the test answers.
class _FileDialog extends FilePickerPlatform {
  final answer = Completer<PlatformFile?>();
  bool isOpen = false;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    isOpen = true;
    return answer.future;
  }
}

class _Manager extends ExtensionManager {
  _Manager(this.plugin);

  final SkyStreamProvider plugin;

  @override
  List<SkyStreamProvider> build() => [plugin];
}

class _Binding extends AutomatedTestWidgetsFlutterBinding
    with AppBehindFilmBinding {
  /// How often the app was asked whether it ends, and whether something in it says
  /// no.
  int asks = 0;
  bool canEnd = true;

  /// Whether the process is gone.
  bool isGone = false;

  @override
  Future<AppExitResponse> handleRequestAppExit() async {
    asks++;
    return canEnd ? super.handleRequestAppExit() : AppExitResponse.cancel;
  }

  /// As the engines do it. Both ask the app and end the process once it agrees, but
  /// Linux' answers what the app said, and Windows' "cancel", at once.
  @override
  Future<AppExitResponse> exitApplication(
    AppExitType type, [
    int code = 0,
  ]) async {
    Future<AppExitResponse> ask() async {
      final answer = await handleRequestAppExit();
      if (answer == AppExitResponse.exit) isGone = true;
      return answer;
    }

    if (type == AppExitType.required) {
      isGone = true;
      return AppExitResponse.exit;
    }
    if (defaultTargetPlatform != TargetPlatform.windows) return ask();
    unawaited(ask());
    return AppExitResponse.cancel;
  }
}

/// A store that takes until [stored] with what it was given.
class _SlowStore extends Fake implements HistoryStore {
  _SlowStore(this.stored);

  final Future<void> stored;

  @override
  Future<void> settled() => stored;
}

/// The same for the marks of episodes, and for what the trackers are to hear.
class _SlowMarks extends Fake implements EpisodeWatchStore {
  _SlowMarks(this.stored);

  final Future<void> stored;

  @override
  Future<void> settled() => stored;
}

class _SlowTrackers extends FakeWatchTracker {
  _SlowTrackers(this.kept);

  final Future<void> kept;

  @override
  Future<void> settled() => kept;
}

class _Places extends MuteWatchHistory {
  _Places(this.places);

  final List<Duration> places;

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    places.add(Duration(milliseconds: position));
  }
}

/// Linux is where the embedder says `hidden`, and Windows where it doesn't.
const _both = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

const _a = 'https://a.test/film.mp4';
const _b = 'https://b.test/film.mp4';
const _two = [
  StreamResult(url: _a, source: 'A'),
  StreamResult(url: _b, source: 'B'),
];
const _at = Duration(minutes: 2);

/// What a provider gives when it is asked for the links once more.
final _new = [for (final it in _two) it.copyWith(url: '${it.url}?new')];

/// The app under the player: what its root does for the two windows.
class _App extends ConsumerStatefulWidget {
  const _App();

  @override
  ConsumerState<_App> createState() => _AppState();
}

class _AppState extends ConsumerState<_App> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(playerWindowGuardProvider, (_, _) {});
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  final binding = _Binding();
  late FakePlayerEngine engine;
  late FakeWindowManager app;

  /// What the app asked for as a source expired.
  late List<StreamResult> asked;

  /// The computer, if it isn't one with memory enough for everything.
  DeviceFacts? facts;

  /// The links it is given for that.
  late FutureOr<List<StreamResult>?> Function() links;

  FakeEngineWindow player() => engine.window!;

  /// What happens to the two windows, in order.
  late List<String> windows;

  FakePlayerEngine withWindow() => FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      ownsWindow: true,
      controlsDrawnByEngine: true,
    ),
  );

  setUpAll(OsdTextMeasurer.load);
  setUp(() {
    installEngineMocks();
    engine = withWindow();
    asked = [];
    links = () => _new;
    facts = null;
    windows = [];
    debugWaylandSession = false;
    binding
      ..asks = 0
      ..canEnd = true
      ..isGone = false;
  });
  tearDown(() async {
    removeEngineMocks();
    FakeWindowManager.remove();
    debugWaylandSession = null;
    fullScreenModeActive.value = false;
    expect(binding.isBehindFilm, isFalse);
    await FakeWindowManager.say(AppLifecycleState.resumed);
  });

  /// The player over the app, with its first source being opened.
  Future<void> open(
    WidgetTester tester, {
    List<StreamResult>? sources = _two,
    MultimediaItem? item,
    Episode? episode,
    bool minded = true,
    Future<CheckResult> Function(StreamResult) check = goneCheck,
    Preferences? preferences,
    Future<void>? stored,
    Future<void>? marked,
    Future<void>? told,
    List<Override> overrides = const [],
  }) async {
    app = FakeWindowManager(
      linux: defaultTargetPlatform == TargetPlatform.linux,
    )..install();
    app.onCall = (call) {
      if (call != 'hide' && call != 'show') return;
      final isUp = engine.window?.isVisible ?? false;
      windows.add('app $call, player ${isUp ? 'up' : 'gone'}');
    };
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      pushed: true,
      below: const _App(),
      preloadedStreams: sources,
      item: item,
      episode: episode,
      videoUrl: episode?.url,
      overrides: [
        preferencesProvider.overrideWithValue(
          preferences ?? await testPreferences(),
        ),
        sourceCheckProvider.overrideWithValue(check),
        historyStoreProvider.overrideWithValue(
          _SlowStore(stored ?? Future.value()),
        ),
        episodeWatchStoreProvider.overrideWithValue(
          _SlowMarks(marked ?? Future.value()),
        ),
        watchTrackerProvider.overrideWithValue(
          _SlowTrackers(told ?? Future.value()),
        ),
        if (!minded) filmWindowProvider.overrideWithValue(null),
        if (facts case final facts?)
          deviceFactsProvider.overrideWithValue(facts),
        linkReloadProvider.overrideWithValue(({
          required item,
          required episode,
          required videoUrl,
          required playing,
          required quietly,
          required scope,
        }) async {
          asked.add(playing);
          return links();
        }),
        ...overrides,
      ],
    );
  }

  /// What was opened shows its picture and stands at [_at].
  Future<void> picture(WidgetTester tester) async {
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
    await settle(tester);
  }

  Future<void> play(WidgetTester tester) async {
    await open(tester);
    await picture(tester);
    expect((app.visible, player().isVisible), (false, true));
  }

  NavigatorState navigator(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> close(WidgetTester tester) async {
    if (navigator(tester).canPop()) {
      navigator(tester).popUntil((route) => route.isFirst);
    }
    await settle(tester);
    // The transition out, and the watch's last look.
    await tester.pump(const Duration(seconds: 3));
  }

  /// What stands in mpv's window.
  OsdPlayerViewState drawn(WidgetTester tester) =>
      tester.state(find.byType(OsdPlayerView));

  Offset placeOf(WidgetTester tester, String id) =>
      drawn(tester).scenes.values
          .expand(partsOf)
          .where((found) => found.$1.id == id)
          .map((found) => (found.$1 as OsdBox).rect.shift(found.$2).center)
          .first;

  group('the app is back', () {
    testWidgets(
      'as the viewer goes back, before the film has gone',
      variant: _both,
      (tester) async {
        await play(tester);
        await tester.binding.handlePopRoute();
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(PlayerScreen), findsNothing);
        expect(windows, ['app hide, player up', 'app show, player up']);
        expect(player().calls.last, 'hide', reason: 'before the engine ends');
        expect(engine.calls.last, 'dispose');
        expect(app.visible, isTrue);
        await close(tester);
      },
    );

    /// What the app asked of the system meanwhile, such as to end it.
    List<String> toSystem(WidgetTester tester) {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return calls;
    }

    // The film's window takes keys until the app's is back, and goes after it.
    for (final (name, between) in [
      ('a film', false),
      ('the line between two videos', true),
    ]) {
      testWidgets(
        'once, however often the viewer leaves $name',
        variant: _both,
        (tester) async {
          await play(tester);
          if (between) {
            engine.fail(FailureKind.source);
            await settle(tester);
          }
          final asked = toSystem(tester);
          engine.osd!
            ..press('ESC')
            ..press('ESC')
            ..press('STOP');
          await tester.pump();
          engine.osd!.press('ESC');
          await settle(tester);
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(PlayerScreen), findsNothing);
          expect(find.byType(_App), findsOneWidget);
          expect(asked, isNot(contains('SystemNavigator.pop')));
          await close(tester);
        },
      );
    }

    testWidgets('when the page is taken away under the film', variant: _both, (
      tester,
    ) async {
      await play(tester);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(windows.last, 'app show, player up');
      expect(engine.calls.last, 'dispose');
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets(
      "when the film's window is lost, and goes again for the "
      'next picture',
      variant: _both,
      (tester) async {
        await play(tester);
        player().lose();
        await settle(tester);
        expect(windows.last, 'app show, player gone');
        expect(opens(engine), hasLength(greaterThan(1)));
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        await close(tester);
      },
    );

    testWidgets(
      'when nothing plays any more, and Retry takes the film up '
      'again',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(app.visible, isFalse, reason: 'the next source is on its way');
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(
          playerHooks(tester).debugSession.viewState.value.stage.name,
          'failed',
        );
        expect(windows.last, 'app show, player up');
        expect(player().isVisible, isFalse);

        playerHooks(tester).debugSession.retry();
        await settle(tester);
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        await close(tester);
      },
    );
  });

  // The viewer sees one window, so its close button does the same with a film in it.
  group("the film's window closes the app", () {
    /// Every way there is: the button in the corner, and the system's own (Alt+F4,
    /// the taskbar's menu).
    final ways = <String, Future<void> Function(WidgetTester)>{
      'by its button': (tester) async {
        final at = placeOf(tester, WindowCorner.idOf(WindowButton.close));
        engine.osd!
          ..move(at.dx, at.dy)
          ..press('MBTN_LEFT');
      },
      'by the system': (_) async => player().requestClose(),
    };

    /// The process would be gone now.
    void isGone() => binding.isBehindFilm = false;

    for (final MapEntry(key: how, value: closes) in ways.entries) {
      testWidgets(
        '$how, with the place stored and the engine gone before',
        variant: _both,
        (tester) async {
          final stored = Completer<void>();
          final places = <Duration>[];
          await open(
            tester,
            stored: stored.future,
            overrides: [
              watchHistoryProvider.overrideWith(() => _Places(places)),
            ],
          );
          await picture(tester);
          await report(
            tester,
            engine,
            position: _at + const Duration(minutes: 1),
          );
          engine.osd!.move(700, 400);
          await settle(tester);

          await closes(tester);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(binding.asks, 1);
          expect(player().isVisible, isFalse, reason: 'at once');
          expect(app.visible, isFalse);
          await tester.pump(const Duration(seconds: 1));
          expect(
            binding.isGone,
            isFalse,
            reason: 'the place is not stored yet',
          );
          stored.complete();
          await tester.pump();
          await tester.pump();
          expect(binding.isGone, isTrue);
          expect(places.last, _at + const Duration(minutes: 1));
          expect(engine.calls.where((it) => it == 'dispose'), hasLength(1));
          // The app's window has not come back for a moment.
          expect(windows, ['app hide, player up']);

          isGone();
          await close(tester);
          expect(engine.calls.where((it) => it == 'dispose'), hasLength(1));
        },
      );
    }

    // Both are of the same moment as the place: whoever leaves in the credits has
    // seen it.
    testWidgets(
      "with the episode's mark and the trackers' last word kept before",
      variant: _both,
      (tester) async {
        final marked = Completer<void>(), told = Completer<void>();
        await open(tester, marked: marked.future, told: told.future);
        await picture(tester);
        player().requestClose();
        await settle(tester);
        expect(binding.isGone, isFalse, reason: 'neither is kept yet');
        marked.complete();
        await settle(tester);
        expect(binding.isGone, isFalse, reason: 'the trackers would not hear');
        told.complete();
        await settle(tester);
        expect(binding.isGone, isTrue);
        isGone();
        await close(tester);
      },
    );

    testWidgets('once, however often that is asked', variant: _both, (
      tester,
    ) async {
      await play(tester);
      player()
        ..requestClose()
        ..requestClose();
      await settle(tester);
      expect(binding.asks, 1);
      expect(windows, ['app hide, player up']);
      isGone();
      await close(tester);
    });

    testWidgets('between two videos too', variant: _both, (tester) async {
      await play(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      player().requestClose();
      await settle(tester);
      expect(binding.asks, 1);
      expect(windows, ['app hide, player up']);
      isGone();
      await close(tester);
    });

    testWidgets(
      'and where something in the app says no, its window is back without the '
      'film',
      variant: _both,
      (tester) async {
        binding.canEnd = false;
        await play(tester);
        player().requestClose();
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(binding.asks, 1);
        expect(windows.last, startsWith('app show'));
        expect(app.visible, isTrue);
        expect(find.byType(PlayerScreen), findsNothing);
        await close(tester);
      },
    );

    testWidgets(
      'and a store that hangs keeps it for two seconds at most',
      variant: _both,
      (tester) async {
        final never = Completer<void>();
        await open(tester, stored: never.future);
        await picture(tester);
        player().requestClose();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1800));
        expect(binding.isGone, isFalse);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(binding.isGone, isTrue);
        isGone();
        await close(tester);
      },
    );
  });

  testWidgets(
    'a window that never comes up leaves the app where it is',
    variant: _both,
    (tester) async {
      player().canComeUp = false;
      await open(tester);
      engine.becomeReady(duration: filmLength);
      await settle(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(windows, isEmpty);
      expect(app.visible, isTrue);
      await close(tester);
    },
  );

  testWidgets('the window knows its place before every open', variant: _both, (
    tester,
  ) async {
    final opened = <int>[];
    engine.onOpen = () async {
      opened.add(player().calls.where((it) => it.contains('frame=')).length);
    };
    await open(tester);
    expect(opened, [1]);
    await close(tester);
  });

  group('while the app is hidden behind the film', () {
    testWidgets('a dead link goes to the next source', variant: _both, (
      tester,
    ) async {
      await play(tester);
      expect(binding.lifecycleState, AppLifecycleState.inactive);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, 'open:$_b@120000');
      await close(tester);
    });

    testWidgets('one that ran out is asked for again', variant: _both, (
      tester,
    ) async {
      await play(tester);
      engine.fail(FailureKind.expired, httpStatus: 403);
      await settle(tester);
      expect(asked.single.url, _a);
      expect(opens(engine).last, 'open:$_a?new@120000');
      await close(tester);
    });

    testWidgets(
      'the countdown starts the next episode, in the same window',
      variant: _both,
      (tester) async {
        Episode episode(int number) => Episode(
          name: 'Ep $number',
          url: 'https://example.com/e$number.mp4',
          season: 1,
          episode: number,
        );
        final first = episode(1);
        await open(
          tester,
          sources: null,
          episode: first,
          item: MultimediaItem(
            title: 'Show',
            url: 'https://example.com/show',
            posterUrl: '',
            contentType: MultimediaContentType.series,
            episodes: [first, episode(2)],
            provider: 'Remote',
          ),
        );
        await picture(tester);
        expect(app.visible, isFalse);
        for (final left in const [
          Duration(seconds: 12),
          Duration(seconds: 11),
        ]) {
          await report(tester, engine, position: filmLength - left);
        }
        // In the film's window, which draws the controls itself.
        expect(engine.osd!.layers.keys, contains(OsdLayer.prompts.index));
        await playFor(tester, const Duration(seconds: 16));
        await settle(tester);
        expect(opens(engine), hasLength(2));
        expect(
          opens(engine).last,
          startsWith('open:https://example.com/e2.mp4'),
        );
        expect(windows, ['app hide, player up']);
        expect(
          player().calls.lastWhere((it) => it.contains('title=')),
          contains('Ep 2'),
        );
        await close(tester);
      },
    );
  });

  /// What stands in the film's own window.
  group('between two videos', () {
    /// Time goes by, and the app draws no frame: on Linux it may not, as long as
    /// its window is hidden.
    Future<void> unseen(
      WidgetTester tester, [
      Duration time = const Duration(milliseconds: 600),
    ]) => tester.binding.delayed(time);

    List<String> said(WidgetTester tester) => [
      for (final scene in drawn(tester).scenes.values)
        for (final (part, _) in partsOf(scene))
          if (part case OsdText(:final text)) text,
    ];

    Iterable<int> up() => engine.osd!.layers.keys;
    final line = {OsdLayer.spinner.index, OsdLayer.notice.index};

    testWidgets(
      'a first source that dies shows no window, and no line',
      variant: _both,
      (tester) async {
        await open(tester);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine), hasLength(2));
        expect(player().isVisible, isFalse);
        expect(windows, isEmpty);
        expect(up(), isEmpty);
        await picture(tester);
        expect(windows, ['app hide, player up']);
        await close(tester);
      },
    );

    testWidgets(
      'a line says what is tried, without a frame of the app',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        expect(opens(engine).last, startsWith('open:$_b'));
        expect(up().toSet(), line);
        expect(said(tester), ['Trying B']);
        expect(player().isVisible, isTrue);

        // The next picture brings its controls, and they answer.
        engine.becomeReady(duration: filmLength);
        await unseen(tester);
        expect(up(), isNot(contains(OsdLayer.notice.index)));
        engine.osd!.move(700, 500);
        await unseen(tester);
        expect(up(), contains(OsdLayer.buttons.index));
        engine.calls.clear();
        engine.osd!.press('SPACE');
        await unseen(tester);
        expect(engine.calls, contains('pause'));
        await close(tester);
      },
    );

    testWidgets(
      'the mouse brings the title, whose Back leaves the player',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        engine.osd!.move(700, 500);
        await unseen(tester);
        expect(up().toSet(), {
          OsdLayer.title.index,
          OsdLayer.corner.index,
          ...line,
        });
        // It goes by itself, and comes again.
        await unseen(tester, const Duration(seconds: 4));
        expect(up().toSet(), line);
        engine.osd!.move(700, 510);
        await unseen(tester);
        final back = placeOf(tester, PlayerStop.back.name);
        engine.osd!.move(back.dx, back.dy);
        await unseen(tester, const Duration(seconds: 5));
        expect(up(), contains(OsdLayer.title.index), reason: 'the mouse is on');
        engine.osd!.press('MBTN_LEFT');
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(PlayerScreen), findsNothing);
        expect(windows.last, 'app show, player up');
        expect(up(), isEmpty);
        await close(tester);
      },
    );

    testWidgets(
      'Escape leaves full screen first, and then the player',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        engine.osd!.press('f');
        await unseen(tester);
        expect(player().isFullscreen, isTrue);
        engine.osd!.press('ESC');
        await unseen(tester);
        expect(player().isFullscreen, isFalse);
        expect(find.byType(PlayerScreen), findsOneWidget);
        engine.osd!.press('ESC');
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(PlayerScreen), findsNothing);
        await close(tester);
      },
    );

    testWidgets(
      'the options panel stays as it is, and Escape closes it',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.osd!.press('o');
        await unseen(tester);
        expect(up(), contains(OsdLayer.panel.index));
        engine.osd!.press('RIGHT');
        await unseen(tester);
        final before = said(tester);

        engine.fail(FailureKind.source);
        await unseen(tester, const Duration(seconds: 3));
        expect(opens(engine).last, startsWith('open:$_b'));
        expect(up(), contains(OsdLayer.panel.index));
        engine.becomeReady(duration: filmLength);
        await unseen(tester);
        expect(up(), contains(OsdLayer.panel.index));
        expect(said(tester), containsAll(before.take(3)));

        // Closed under the next one, it leaves the line.
        engine.fail(FailureKind.source);
        await unseen(tester);
        engine.osd!.press('ESC');
        await unseen(tester);
        expect(up(), isNot(contains(OsdLayer.panel.index)));
        await close(tester);
      },
    );

    testWidgets(
      'the options panel goes for the app to say that nothing plays',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.osd!.press('o');
        await unseen(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        expect(up(), contains(OsdLayer.panel.index));
        engine.fail(FailureKind.source);
        await unseen(tester);
        expect(up(), isEmpty);
        expect(app.visible, isTrue);
        await close(tester);
      },
    );

    testWidgets(
      'closed while the next source is tried, the options panel leaves the '
      'line',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.osd!.press('o');
        await unseen(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        engine.osd!.press('ESC');
        await unseen(tester);
        expect(up().toSet(), line);
        expect(said(tester), ['Trying B']);
        await close(tester);
      },
    );

    testWidgets(
      'a message is the app\'s own while its window is in front',
      variant: _both,
      (tester) async {
        await open(tester);
        final screen = tester.state<State<PlayerScreen>>(
          find.byType(PlayerScreen),
        );
        (screen as PlayerSessionHost).showToast(const SourceRestoredNotice());
        await settle(tester);
        expect(
          find.textContaining('That source would not play'),
          findsOneWidget,
        );
        // Much later it isn't said once more.
        await tester.pump(const Duration(seconds: 5));
        await picture(tester);
        expect(
          said(tester).where((text) => text.startsWith('That source')),
          isEmpty,
        );
        await close(tester);
      },
    );

    testWidgets(
      'a message waits for the next film, whose own window shows it',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        drawn(tester).toast(
          const NfToast('That source would not play. Back to the one before.'),
        );
        await unseen(tester);
        expect(said(tester), ['Trying B']);
        engine.becomeReady(duration: filmLength);
        await unseen(tester);
        expect(
          said(tester),
          contains(startsWith('That source would not play')),
        );
        await close(tester);
      },
    );

    group('while the links of the next episode are asked for', () {
      late StandInHostChecks checks;
      late _Plugin plugin;
      setUp(() {
        checks = StandInHostChecks();
        plugin = _Plugin();
      });

      /// The first episode has played, and the second one waits for its links.
      Future<void> next(WidgetTester tester) async {
        Episode episode(int number) => Episode(
          name: 'Ep $number',
          url: 'https://nimbus.test/$number',
          season: 1,
          episode: number,
        );
        final first = episode(1);
        await open(
          tester,
          sources: null,
          episode: first,
          item: MultimediaItem(
            title: 'Show',
            url: 'https://nimbus.test/show',
            posterUrl: '',
            contentType: MultimediaContentType.series,
            episodes: [first, episode(2)],
            provider: 'test.nimbus',
          ),
          overrides: [
            hostChecksProvider.overrideWithValue(checks),
            extensionManagerProvider.overrideWith(() => _Manager(plugin)),
          ],
        );
        plugin.asks.single.complete(const [StreamResult(url: _a, source: 'A')]);
        await picture(tester);
        expect(app.visible, isFalse);
        engine.osd!.press('Shift+n');
        await unseen(tester);
        expect(plugin.asks, hasLength(2));
      }

      testWidgets('a line says so', variant: _both, (tester) async {
        await next(tester);
        expect(up().toSet(), line);
        expect(said(tester).single, contains('Nimbus'));
        plugin.asks.last.complete(const [StreamResult(url: _b, source: 'B')]);
        await unseen(tester);
        expect(said(tester), ['Trying B']);
        engine.becomeReady(duration: filmLength);
        await unseen(tester);
        expect(windows, ['app hide, player up']);
        expect(up(), isNot(contains(OsdLayer.spinner.index)));
        await close(tester);
      });

      testWidgets(
        'a check of the site is told, and one that needs a person brings the '
        "app's window back until the picture",
        variant: _both,
        (tester) async {
          await next(tester);
          checks.met('nimbus.test', source: 'js:nimbus');
          await unseen(tester, const Duration(milliseconds: 1500));
          expect(said(tester).single, contains('Checking nimbus.test'));
          checks.met(
            'nimbus.test',
            source: 'js:nimbus',
            state: HostCheckState.needsPerson,
          );
          await unseen(tester, const Duration(milliseconds: 1500));
          expect(windows.last, 'app show, player up');
          expect(player().isVisible, isFalse);
          expect(up(), isEmpty);
          await settle(tester);
          expect(find.text('Verify'), findsOneWidget);

          plugin.asks.last.complete(const [StreamResult(url: _b, source: 'B')]);
          await settle(tester);
          expect(app.visible, isTrue, reason: 'nothing to see yet');
          await picture(tester);
          expect(windows.last, 'app hide, player up');
          engine.osd!.press('UP');
          await unseen(tester);
          expect(up(), contains(OsdLayer.buttons.index));
          await close(tester);
        },
      );
    });

    testWidgets(
      'nothing plays any more: the line goes with the window',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        engine.fail(FailureKind.source);
        await unseen(tester);
        expect(up(), isEmpty);
        expect(player().isVisible, isFalse);
        expect(app.visible, isTrue);
        await close(tester);
      },
    );

    testWidgets(
      'a check in the middle: the line goes, and the film has its controls '
      'after it',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.fail(FailureKind.source);
        await settle(tester);
        unawaited(
          navigator(tester).push(
            MaterialPageRoute<void>(builder: (_) => const Text('A check')),
          ),
        );
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(app.visible, isTrue);
        expect(up(), isEmpty);
        navigator(tester).pop();
        await settle(tester);
        expect(up(), isEmpty, reason: 'the window comes with the picture');
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        engine.osd!.press('UP');
        await unseen(tester);
        expect(up(), contains(OsdLayer.buttons.index));
        await close(tester);
      },
    );
  });

  testWidgets(
    'nothing moves in the app behind the film, and the wheel turns again once '
    'the app is back',
    variant: _both,
    (tester) async {
      int moving() => tester.binding.transientCallbackCount;
      final wheel = find.descendant(
        of: find.byKey(PlayerKeys.startupView),
        matching: find.byType(NfSpinner),
      );
      await open(tester);
      expect(wheel, findsWidgets);
      expect(moving(), greaterThan(0));
      await picture(tester);
      expect((app.visible, moving()), (false, 0));

      engine.fail(FailureKind.source);
      await settle(tester);
      expect(wheel, findsWidgets);
      expect((app.visible, moving()), (false, 0));

      // Something that leaves the player in sight around it.
      unawaited(
        navigator(tester).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (_, _, _) => const Center(child: Text('A question')),
          ),
        ),
      );
      await settle(tester);
      expect(app.visible, isTrue);
      expect(wheel, findsWidgets);
      expect(moving(), greaterThan(0));
      navigator(tester).pop();
      await settle(tester);
      await close(tester);
    },
  );

  group('something of the app over the player', () {
    Future<void> ask(WidgetTester tester) async {
      unawaited(
        navigator(
          tester,
        ).push(MaterialPageRoute<void>(builder: (_) => const Text('A check'))),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> answer(WidgetTester tester) async {
      navigator(tester).pop();
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets(
      'stops the film, and it goes on from its place',
      variant: _both,
      (tester) async {
        await play(tester);
        await ask(tester);
        expect(windows.last, 'app show, player up');
        expect(player().isVisible, isFalse);
        expect(engine.calls, contains('stop'));
        expect(find.text('A check'), findsOneWidget);
        // However long it takes, nothing is given up on.
        await playFor(tester, const Duration(minutes: 2));
        expect(opens(engine), hasLength(1));

        await answer(tester);
        expect(opens(engine), ['open:$_a@0', 'open:$_a@120000']);
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        await close(tester);
      },
    );

    testWidgets('leaves a paused film paused', variant: _both, (tester) async {
      await play(tester);
      await playerHooks(tester).debugPlayback.pause();
      await report(tester, engine, paused: true, position: _at);
      await ask(tester);
      await answer(tester);
      expect(opens(engine).last, 'open:$_a@120000:paused');
      await close(tester);
    });

    testWidgets(
      'holds up the source that is opened meanwhile',
      variant: _both,
      (tester) async {
        await play(tester);
        final session = playerHooks(tester).debugSession;
        await ask(tester);
        session.retry();
        // However long it takes, nothing is given up on.
        await playFor(tester, const Duration(minutes: 2));
        expect(opens(engine), hasLength(1));
        expect(app.visible, isTrue);
        await answer(tester);
        expect(opens(engine), hasLength(2));
        await close(tester);
      },
    );

    testWidgets(
      'has the keys, also those that the film still gets',
      variant: _both,
      (tester) async {
        await play(tester);
        unawaited(
          navigator(tester).push(
            MaterialPageRoute<void>(builder: (_) => const Text('A check')),
          ),
        );
        engine.osd!.press('ESC');
        await tester.pump();
        engine.osd!.press('ESC');
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('A check'), findsOneWidget);
        await answer(tester);
        expect(opens(engine), hasLength(2));
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        engine.osd!.press('ESC');
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(PlayerScreen), findsNothing);
        await close(tester);
      },
    );

    testWidgets(
      'and leaving from there opens nothing any more',
      variant: _both,
      (tester) async {
        await play(tester);
        await ask(tester);
        await close(tester);
        expect(find.byType(PlayerScreen), findsNothing);
        expect(opens(engine), hasLength(1));
        expect(app.visible, isTrue);
      },
    );

    group('while a new link is asked for,', () {
      /// Makes the links wait for the future of what it returns.
      Completer<List<StreamResult>?> held() {
        final answered = Completer<List<StreamResult>?>();
        links = () => answered.future;
        return answered;
      }

      for (final (name, link, next) in [
        ('opens that one, however late it comes', _new, '$_a?new'),
        ('opens the next source when none comes', null, _b),
      ]) {
        testWidgets(name, variant: _both, (tester) async {
          final answered = held();
          await open(tester);
          engine.fail(FailureKind.expired, httpStatus: 410);
          await settle(tester);
          await ask(tester);
          await answer(tester);
          expect(opens(engine), ['open:$_a@0'], reason: 'not that again');

          answered.complete(link);
          await settle(tester);
          expect(asked, hasLength(1));
          expect(opens(engine), ['open:$_a@0', 'open:$next@0']);
          await close(tester);
        });
      }

      // Only a check has refused that source: the engine was still at it.
      for (final (name, link, next) in [
        ('opens it for a source that was still opening', _new, '$_b?new'),
        ('goes on with that source when none comes', null, _b),
      ]) {
        testWidgets(
          name,
          variant: _both,
          (tester) => http.runWithClient(
            () async {
              final answered = held();
              await play(tester);
              engine.fail(FailureKind.source);
              await settle(tester);
              expect(opens(engine).last, 'open:$_b@120000');
              expect(asked.single.url, _b);
              await ask(tester);
              await answer(tester);
              expect(opens(engine), hasLength(2));

              answered.complete(link);
              await settle(tester);
              expect(opens(engine), hasLength(3));
              expect(opens(engine).last, 'open:$next@120000');
              await close(tester);
            },
            () => MockClient(
              (request) async => http.Response(
                '',
                '${request.url}' == _b ? 403 : 206,
                headers: const {
                  'content-type': 'video/mp4',
                  'content-range': 'bytes 0-0/1000',
                },
              ),
            ),
          ),
        );
      }
    });

    for (final (name, breakOff)
        in <(String, Future<void> Function(WidgetTester))>[
          (
            'a source that failed',
            (tester) async => engine.fail(FailureKind.network),
          ),
          (
            'a picture that stood still',
            (tester) async {
              for (var s = 0; s < 40; s++) {
                await report(
                  tester,
                  engine,
                  state: PlaybackState.buffering,
                  position: _at,
                  buffered: _at,
                );
                await tester.pump(const Duration(seconds: 1));
              }
            },
          ),
        ]) {
      testWidgets(
        'opens nothing where $name was given up on meanwhile',
        variant: _both,
        (tester) async {
          links = () => null;
          final checked = Completer<CheckResult>();
          var checks = 0;
          await open(
            tester,
            sources: [_two.first],
            check: (_) {
              checks++;
              return checked.future;
            },
          );
          await picture(tester);
          final view = playerHooks(tester).debugSession.viewState;
          await breakOff(tester);
          await settle(tester);
          expect(checks, 1);
          await ask(tester);
          checked.complete(await goneCheck(_two.first));
          await settle(tester);
          await waitGone(tester);
          expect(view.value.stage.name, 'failed');

          await answer(tester);
          expect(view.value.stage.name, 'failed');
          expect(opens(engine), hasLength(1));
          expect(app.visible, isTrue);
          await close(tester);
        },
      );
    }

    testWidgets('is not the panel of the player itself', variant: _both, (
      tester,
    ) async {
      await play(tester);
      engine.osd!.press('o');
      await settle(tester);
      expect(engine.osd!.layers.keys, contains(OsdLayer.panel.index));
      expect(player().isVisible, isTrue);
      expect(windows, ['app hide, player up']);
      await close(tester);
    });

    for (final (what, key, layer) in [
      ('the options panel', 'o', OsdLayer.panel),
      ('the bars', 'UP', OsdLayer.buttons),
    ]) {
      testWidgets(
        'comes in front of $what in the film\'s window too',
        variant: _both,
        (tester) async {
          await play(tester);
          engine.osd!.press(key);
          await settle(tester);
          expect(engine.osd!.layers.keys, contains(layer.index));
          await ask(tester);
          expect(windows.last, 'app show, player up');
          expect((app.visible, player().isVisible), (true, false));

          await answer(tester);
          expect(opens(engine).last, 'open:$_a@120000');
          await picture(tester);
          expect(windows.last, 'app hide, player up');
          // Nothing of it is in the way of leaving.
          for (var presses = 0; presses < 3; presses++) {
            if (find.byType(PlayerScreen).evaluate().isEmpty) break;
            engine.osd!.press('ESC');
            await settle(tester);
          }
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(PlayerScreen), findsNothing);
          expect((app.visible, player().isVisible), (true, false));
          await close(tester);
        },
      );
    }

    testWidgets(
      'comes in front with Escape at the latest, should the hidden window have '
      'drawn no frame since',
      variant: _both,
      (tester) async {
        await play(tester);
        unawaited(
          navigator(tester).push(
            MaterialPageRoute<void>(builder: (_) => const Text('A check')),
          ),
        );
        await tester.binding.delayed(const Duration(seconds: 2));
        expect((app.visible, player().isVisible), (false, true));
        engine.osd!.press('ESC');
        await tester.binding.delayed(const Duration(seconds: 2));
        expect((app.visible, player().isVisible), (true, false));

        await settle(tester);
        expect(find.text('A check'), findsOneWidget);
        await answer(tester);
        expect(opens(engine).last, 'open:$_a@120000');
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        await close(tester);
      },
    );

    testWidgets(
      'and has gone again before the app drew a frame: the film goes on',
      variant: _both,
      (tester) async {
        await play(tester);
        unawaited(
          navigator(tester).push(
            MaterialPageRoute<void>(builder: (_) => const Text('A check')),
          ),
        );
        engine.osd!.press('ESC');
        await tester.binding.delayed(const Duration(seconds: 2));
        expect((app.visible, player().isVisible), (true, false));
        await answer(tester);
        expect(opens(engine).last, 'open:$_a@120000');
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        await close(tester);
      },
    );

    testWidgets(
      'over a film that has ended leaves the player as it goes, not an empty '
      'page',
      variant: _both,
      (tester) async {
        await play(tester);
        await report(tester, engine, position: filmLength);
        engine.end();
        await settle(tester);
        final session = playerHooks(tester).debugSession;
        expect(session.viewState.value.ended, isNotNull);
        await ask(tester);
        expect(find.text('A check'), findsOneWidget);
        expect((app.visible, player().isVisible), (true, false));
        await answer(tester);
        expect(find.byType(PlayerScreen), findsNothing);
        expect((app.visible, player().isVisible), (true, false));
        expect(opens(engine), hasLength(1));
        await close(tester);
      },
    );

    testWidgets(
      'comes in front of the panel that has outlived its source',
      variant: _both,
      (tester) async {
        links = () => Completer<List<StreamResult>?>().future;
        await play(tester);
        engine.osd!.press('o');
        await settle(tester);
        engine.fail(FailureKind.expired, httpStatus: 403);
        await settle(tester);
        expect((app.visible, player().isVisible), (false, true));
        await ask(tester);
        expect((app.visible, player().isVisible), (true, false));
        await close(tester);
      },
    );

    testWidgets(
      'and the panel there offers a second subtitle, as the engine shows two',
      variant: _both,
      (tester) async {
        await play(tester);
        engine.setTracks([
          for (final language in ['en', 'hi'])
            TrackInfo(
              ref: TrackRef(TrackType.text, 's:$language'),
              label: language,
              language: language,
            ),
        ]);
        await settle(tester);
        engine.osd!.press('o');
        await settle(tester);
        final tab = placeOf(tester, 'panel.tab.subtitles');
        engine.osd!
          ..move(tab.dx, tab.dy)
          ..press('MBTN_LEFT');
        await settle(tester);
        final ids = {
          for (final (part, _) in drawn(tester).scenes.values.expand(partsOf))
            part.id,
        };
        expect(ids, contains('panel.row.second'));
        await close(tester);
      },
    );

    testWidgets(
      'and what the panel there cannot save is said there',
      variant: _both,
      (tester) async {
        await open(
          tester,
          preferences: FullPreferences(),
          overrides: playerSettingsInPreferences,
        );
        await picture(tester);
        engine.osd!.press('o');
        await settle(tester);
        for (final id in ['tab.subtitles', 'row.style', 'row.size']) {
          final at = placeOf(tester, 'panel.$id');
          engine.osd!
            ..move(at.dx, at.dy)
            ..press('MBTN_LEFT');
          await settle(tester);
        }
        engine.osd!.press('RIGHT');
        await settle(tester);
        final toast = drawn(tester).scenes[OsdLayer.toast];
        expect([
          for (final (part, _) in partsOf(toast ?? const OsdScene([])))
            if (part case OsdText(:final text)) text,
        ], contains(startsWith("Couldn't save this.")));
        expect(find.textContaining("Couldn't save"), findsNothing);
        await close(tester);
      },
    );

    testWidgets('nor a dial or a menu of its own', variant: _both, (
      tester,
    ) async {
      await play(tester);
      final osd = engine.osd!;
      // It is hidden, and the engine is told one place for its subtitles.
      expect(
        find.byType(PlayerSubtitles, skipOffstage: false),
        findsNothing,
        reason: 'the lines of a file are in the window with the film',
      );
      Future<void> over(PlayerStop button, OsdLayer opened) async {
        osd.move(100, 100);
        await settle(tester);
        final at = placeOf(tester, button.name);
        osd
          ..move(at.dx, at.dy)
          ..press('MBTN_LEFT');
        await settle(tester);
        expect(osd.layers.keys, contains(opened.index));
        expect(player().isVisible, isTrue);
        expect(windows, ['app hide, player up']);
        osd.press('ESC');
        await settle(tester);
        expect(osd.layers.keys, isNot(contains(opened.index)));
        expect(find.byType(PlayerScreen), findsOneWidget);
      }

      await over(PlayerStop.speed, OsdLayer.dial);
      // Too narrow for all of the buttons: the rest are in a menu.
      osd.resize(const Size(560, 480));
      await settle(tester);
      await over(PlayerStop.more, OsdLayer.menu);
      await close(tester);
    });

    testWidgets(
      'the dialog for a subtitle file comes in front of the app, and the '
      'options panel is there again after it, with the file',
      variant: _both,
      (tester) async {
        final before = FilePickerPlatform.instance;
        final dialog = _FileDialog();
        FilePickerPlatform.instance = dialog;
        addTearDown(() => FilePickerPlatform.instance = before);
        await play(tester);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(OsdPlayerView)),
        )!;
        engine.osd!.press('o');
        await settle(tester);
        final tab = placeOf(tester, 'panel.tab.subtitles');
        engine.osd!
          ..move(tab.dx, tab.dy)
          ..press('MBTN_LEFT');
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 400));
        final load = drawn(tester).scenes.values
            .expand(partsOf)
            .where((it) => it.$1 is OsdText)
            .firstWhere(
              (it) => (it.$1 as OsdText).text == l10n.loadSubtitleFile,
            );
        final at = (load.$1 as OsdText).at + load.$2;
        engine.osd!
          ..move(at.dx + 4, at.dy + 4)
          ..press('MBTN_LEFT');
        await settle(tester);
        expect(dialog.isOpen, isTrue);
        expect(app.visible, isTrue);
        expect(player().isVisible, isFalse);

        dialog.answer.complete(_PickedFile());
        await settle(tester);
        expect(opens(engine).last, 'open:$_a@120000');
        await picture(tester);
        expect(windows.last, 'app hide, player up');
        expect(engine.osd!.layers.keys, contains(OsdLayer.panel.index));
        expect(engine.calls, contains(startsWith('subtitle:file')));
        await close(tester);
      },
    );

    testWidgets(
      "a dialog of the system's comes in front of the app",
      variant: _both,
      (tester) async {
        await play(tester);
        final file = Completer<String>();
        bool? appWasUp;
        final picked = playerHooks(tester).debugSession.withPerson(() {
          appWasUp = app.visible;
          return file.future;
        });
        await settle(tester);
        expect(appWasUp, isTrue);
        expect(player().isVisible, isFalse);
        file.complete('subtitles.srt');
        await settle(tester);
        expect(await picked, 'subtitles.srt');
        expect(opens(engine).last, 'open:$_a@120000');
        await close(tester);
      },
    );
  });

  group('full screen', () {
    testWidgets(
      "is the film's window's, ends with the film, and waits for it "
      'in a question',
      variant: _both,
      (tester) async {
        await play(tester);
        final session = playerHooks(tester).debugSession;
        session.toggleFullscreen();
        await settle(tester);
        expect(player().isFullscreen, isTrue);
        expect(session.viewState.value.isFullscreen, isTrue);
        expect(app.calls, isNot(contains('fullscreen=true')));

        bool? appWasFull;
        unawaited(session.withPerson(() async => appWasFull = app.fullscreen));
        await settle(tester);
        expect(appWasFull, isFalse);
        await picture(tester);
        expect(player().isFullscreen, isTrue);

        await close(tester);
        expect((app.visible, app.fullscreen), (true, false));
      },
    );

    testWidgets(
      'of the app goes over, and ends with the film',
      variant: _both,
      (tester) async {
        await open(tester);
        app.fullscreen = true;
        await picture(tester);
        expect(player().isFullscreen, isTrue);
        await close(tester);
        expect((app.visible, app.fullscreen), (true, false));
      },
    );

    testWidgets(
      'stays with Full screen mode, whatever the film was in',
      variant: _both,
      (tester) async {
        fullScreenModeActive.value = true;
        await open(tester);
        app.fullscreen = true;
        await picture(tester);
        player().change(fullscreen: false);
        await close(tester);
        expect((app.visible, app.fullscreen), (true, true));
      },
    );
  });

  group("in the film's window the bars", () {
    /// How often they are drawn as a mouse brings them.
    Future<int> pictures(WidgetTester tester) async {
      await play(tester);
      final osd = engine.osd!;
      await tester.pump(const Duration(seconds: 5));
      expect(drawn(tester).scenes.keys, isNot(contains(OsdLayer.scrims)));
      osd.move(200, 200);
      final drawings = <String>{};
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 17));
        drawings.add(osd.layers[OsdLayer.scrims.index]!);
      }
      await close(tester);
      return drawings.length;
    }

    testWidgets('fade', variant: _both, (tester) async {
      expect(await pictures(tester), inInclusiveRange(4, 7));
    });

    testWidgets('come at once for somebody who wants less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      expect(await pictures(tester), 1);
    }, variant: _both);

    testWidgets('come at once on a weak device', variant: _both, (
      tester,
    ) async {
      facts = const DeviceFacts(
        isTv: false,
        isDesktopOs: true,
        osLowRamFlag: true,
        is32BitUserland: false,
        totalRamMb: 1024,
      );
      expect(await pictures(tester), 1);
    });
  });

  testWidgets(
    'where nobody minds the two, the film opens beside the app, and nothing '
    'takes either window away',
    variant: _both,
    (tester) async {
      await open(tester, minded: false);
      await picture(tester);
      expect(opens(engine), hasLength(1));
      expect((app.visible, player().isVisible), (true, true));
      unawaited(
        navigator(
          tester,
        ).push(MaterialPageRoute<void>(builder: (_) => const Text('A check'))),
      );
      await settle(tester);
      expect(player().isVisible, isTrue);
      navigator(tester).pop();
      await settle(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, 'open:$_b@120000');
      await close(tester);
      expect(engine.calls.last, 'dispose');
      expect(windows, isEmpty);
    },
  );

  testWidgets(
    'an engine without a window: the app stays, and nothing is asked '
    'of its window',
    variant: _both,
    (tester) async {
      engine = FakePlayerEngine();
      await open(tester);
      app.asked = 0;
      await firstFrame(tester, engine);
      await report(tester, engine, position: _at);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PlayerScreen)),
      );
      expect(container.read(filmWindowProvider)!.value, isNull);
      await playFor(tester, const Duration(seconds: 10));
      expect(app.asked, 0);
      expect(binding.isBehindFilm, isFalse);
      unawaited(
        navigator(
          tester,
        ).push(MaterialPageRoute<void>(builder: (_) => const Text('A check'))),
      );
      await settle(tester);
      expect(engine.calls, isNot(contains('stop')));
      expect(opens(engine), hasLength(1));
      await close(tester);
    },
  );
}
