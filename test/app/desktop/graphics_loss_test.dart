// The app that starts itself again once Windows has taken its graphics device
// away (NP-07-52): what it puts away, how long it takes for it, and when it
// stays. The runner's part (windows/runner/graphics_loss.cpp) is a made-up
// channel here, and only a Windows machine can try it.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart' show HistoryStore;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show WindowFrame;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/desktop/come_back.dart';
import 'package:skystream/app/desktop/graphics_loss.dart';
import 'package:skystream/app/router/routes.dart' show kTitlePath;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        historyStoreProvider,
        openProfileIdProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/profiles/profile_choice.dart'
    show profileChoiceProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/player.dart'
    show fullScreenModeActive;

import '../../support/fake_running_film.dart';
import '../../support/pump_router_app.dart';
import '../support/fake_window_manager.dart';

final _windows = TargetPlatformVariant.only(TargetPlatform.windows);

const _frame = WindowFrame(x: 100, y: 50, width: 1280, height: 720);

class _Ready extends AppStartup {
  @override
  StartupPhase build() => const StartupReady();
}

class _Starting extends AppStartup {
  @override
  StartupPhase build() => const StartupAsksWho();
}

/// The film's place is written once [written] says so.
class _History extends Fake implements HistoryStore {
  final written = Completer<void>();

  @override
  Future<void> settled() => written.future;
}

void main() {
  late Directory support;
  late FakeWindowManager window;

  setUp(() {
    support = Directory.systemTemp.createTempSync('graphics_loss_');
    talker.history.clear();
  });
  tearDown(() {
    FakeWindowManager.remove();
    support.deleteSync(recursive: true);
  });

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// The runner says that the device is lost, in an app that started itself
  /// again [sinceLast] milliseconds ago. The answer, or null as long as there is
  /// none, stands in what this gives.
  List<Object?> lose({int? sinceLast}) {
    final answers = <Object?>[];
    unawaited(
      messenger().handlePlatformMessage(
        graphicsLossChannel.name,
        graphicsLossChannel.codec.encodeMethodCall(
          MethodCall('lost', sinceLast),
        ),
        (reply) => answers.add(
          reply == null
              ? 'nobody'
              : graphicsLossChannel.codec.decodeEnvelope(reply),
        ),
      ),
    );
    return answers;
  }

  Future<RouterHarness> open(
    WidgetTester tester, {
    String location = '/explore',
    AppStartup Function() startup = _Ready.new,
    List<Override> more = const [],
  }) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      location: location,
      overrides: [
        appStartupProvider.overrideWith(startup),
        appSupportDirectoryProvider.overrideWithValue(support),
        ...more,
      ],
    );
    await tester.pumpAndSettle();
    window = FakeWindowManager()..install();
    app.container.listen(graphicsLossProvider, (_, _) {});
    return app;
  }

  /// The runner's word, and what the app left by the time it answered.
  Future<(Object?, ComeBack)> loseAndRead(WidgetTester tester) async {
    late (Object?, ComeBack) result;
    await tester.runAsync(() async {
      final answers = lose();
      while (answers.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      result = (
        answers.single,
        (await ComeBack.takeFrom(support, isWanted: true))!,
      );
    });
    return result;
  }

  List<String> log() => [for (final it in talker.history) '${it.message}'];

  final item = MultimediaItem(
    title: 'Dark',
    url: 'https://made.up/dark',
    posterUrl: '',
    provider: 'made-up',
    contentType: MultimediaContentType.series,
  );

  testWidgets('leaves the page, who is there and how the window stands', (
    tester,
  ) async {
    final app = await open(tester);
    final id = app.container.read(openProfileIdProvider);
    var hooks = 0;
    app.container
        .read(appLifecycleControllerProvider)
        .addExitHook(() async => hooks++);
    window.maximized = true;

    var (answer, left) = await loseAndRead(tester);
    expect(answer, isTrue);
    expect(left.page, Uri.parse('/explore'));
    expect(left.profile, isNull, reason: 'nobody has said who they are');
    expect(left.window!.stand.maximized, isTrue);
    expect(left.window!.stand.fullscreen, isFalse);
    expect(hooks, 1, reason: 'the runner may end it without asking');

    app.container.read(profileChoiceProvider).make(id);
    window
      ..maximized = false
      ..fullscreen = true;
    (answer, left) = await loseAndRead(tester);
    expect(left.profile, id);
    expect(left.window!.stand.fullscreen, isTrue);
    expect(
      log().where((line) => line.contains('explore')),
      isEmpty,
      reason: 'a page can hold an address of a source',
    );
  }, variant: _windows);

  testWidgets('leaves the film as Back does, with its place written, for its '
      'title', (tester) async {
    final history = _History();
    final app = await open(
      tester,
      more: [historyStoreProvider.overrideWithValue(history)],
    );
    final film = FakeRunningFilm(FilmNow(item: item));
    addTearDown(film.dispose);
    app.container.read(runningFilmProvider).came(film);
    await tester.pump();

    await tester.runAsync(() async {
      final answers = lose();
      final file = File(p.join(support.path, kComeBackFile));
      while (!file.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(film.done, ['leave']);
      expect(answers, isEmpty, reason: 'its place is not written yet');
      history.written.complete();
      while (answers.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final left = await ComeBack.takeFrom(support, isWanted: true);
      expect(left!.page!.path, kTitlePath);
      expect(left.page.toString(), contains('Dark'));
    });
    expect(log().where((line) => line.contains('made.up')), isEmpty);
  }, variant: _windows);

  testWidgets('knows no page while the app is still starting', (tester) async {
    await open(tester, startup: _Starting.new);
    final (answer, left) = await loseAndRead(tester);
    expect(answer, isTrue);
    expect(left.page, isNull);
  }, variant: _windows);

  testWidgets('says yes in time where nothing answers it', (tester) async {
    // In made-up time no file is written either: the disk's answer never comes.
    final app = await open(
      tester,
      more: [historyStoreProvider.overrideWithValue(_History())],
    );
    messenger().setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (_) => Completer<Object?>().future,
    );
    app.container
        .read(appLifecycleControllerProvider)
        .addExitHook(() => Completer<void>().future);
    final film = FakeRunningFilm(FilmNow(item: item));
    addTearDown(film.dispose);
    app.container.read(runningFilmProvider).came(film);
    await tester.pump();

    final answers = lose();
    await tester.pump(const Duration(milliseconds: 1600));
    expect(answers, isEmpty);
    await tester.pump(const Duration(milliseconds: 100));
    expect(answers, [true], reason: 'the runner waits for two seconds');
    // What is still under way ends by its own limits.
    await tester.pump(const Duration(seconds: 3));
  }, variant: _windows);

  testWidgets('stays when it has started itself again less than ten minutes '
      'ago', (tester) async {
    await open(tester);
    Future<Object?> after(Duration time) async {
      late Object? answer;
      await tester.runAsync(() async {
        final answers = lose(sinceLast: time.inMilliseconds);
        while (answers.isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        answer = answers.single;
      });
      return answer;
    }

    expect(await after(const Duration(seconds: 40)), isFalse);
    expect(await after(const Duration(minutes: 9, seconds: 59)), isFalse);
    expect(support.listSync(), isEmpty);
    expect(log().first, contains('40 s after'));
    expect(await after(kLossAgainWithin), isTrue);
  }, variant: _windows);

  testWidgets('is heard on Windows alone, and as long as the app is there', (
    tester,
  ) async {
    await open(tester);
    if (defaultTargetPlatform == TargetPlatform.windows) {
      expect((await loseAndRead(tester)).$1, isTrue);
      await tester.pumpWidget(const SizedBox());
    }
    final answers = lose();
    await tester.pump(const Duration(seconds: 3));
    expect(
      answers,
      anyOf(isEmpty, ['nobody']),
      reason: 'the runner decides by itself',
    );
    expect(support.listSync(), isEmpty);
  }, variant: TargetPlatformVariant.desktop());

  group('whether the app started itself again', () {
    tearDown(
      () => messenger().setMockMethodCallHandler(graphicsLossChannel, null),
    );

    testWidgets('is what the runner says, and no where it says nothing', (
      tester,
    ) async {
      final asked = <String>[];
      for (final says in [true, false, null]) {
        messenger().setMockMethodCallHandler(graphicsLossChannel, (call) async {
          asked.add(call.method);
          return says;
        });
        expect(await wasStartedAgain(), says ?? false);
      }
      expect(asked.toSet(), {'wasStartedAgain'});

      messenger().setMockMethodCallHandler(
        graphicsLossChannel,
        (_) => Completer<Object?>().future,
      );
      bool? answer;
      unawaited(wasStartedAgain().then((it) => answer = it));
      await tester.pump(const Duration(seconds: 1));
      expect(answer, isFalse);

      // A runner without the channel.
      messenger().setMockMethodCallHandler(graphicsLossChannel, null);
      expect(await tester.runAsync(wasStartedAgain), isFalse);
    });
  });

  group('the window of an app that has started itself again', () {
    /// What the runner is asked about places on the screens.
    final places = <Object?>[];

    /// Has the hidden window show as [stand] says, and gives what was done with
    /// it, each with whether it was to be seen by then.
    Future<List<String>> show(
      WidgetTester tester,
      ComeBackWindow stand, {
      bool isOnScreen = true,
    }) async {
      places.clear();
      messenger().setMockMethodCallHandler(graphicsLossChannel, (call) async {
        expect(call.method, 'isOnScreen');
        places.add(call.arguments);
        return isOnScreen;
      });
      addTearDown(
        () => messenger().setMockMethodCallHandler(graphicsLossChannel, null),
      );
      window = FakeWindowManager()..visible = false;
      final done = <String>[];
      window
        ..onCall = ((call) =>
            done.add(window.visible ? '$call in sight' : call))
        ..install();
      bool? isMinimized;
      unawaited(showWindowAgain(stand).then((it) => isMinimized = it));
      for (var i = 0; i < 10 && isMinimized == null; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(isMinimized, stand.isMinimized);
      expect(window.visible, isTrue);
      return done;
    }

    ComeBackWindow at(
      WindowFrame? frame, {
      bool maximized = false,
      bool fullscreen = false,
      bool isMinimized = false,
    }) => (
      stand: (frame: frame, maximized: maximized, fullscreen: fullscreen),
      isMinimized: isMinimized,
    );
    const elsewhere = WindowFrame(x: -1500, y: 60, width: 1000, height: 700);

    testWidgets('comes up at its place', (tester) async {
      expect(await show(tester, at(elsewhere)), [
        'setBounds',
        'show',
        'focus in sight',
      ]);
      expect(window.frame, elsewhere);
      // The middle of its title bar.
      expect(places, [
        [-1000, 80],
      ]);
      expect(places.single, isA<Int32List>());
    }, variant: _windows);

    testWidgets('comes up maximised, over its place', (tester) async {
      final done = await show(tester, at(elsewhere, maximized: true));
      expect(done.take(3), ['setBounds', 'maximize', 'show in sight']);
      expect(window.maximized, isTrue);
      expect(window.frame, elsewhere);
    }, variant: _windows);

    testWidgets('goes into full screen only once it shows', (tester) async {
      final done = await show(tester, at(elsewhere, fullscreen: true));
      expect(done.first, 'setBounds');
      expect(done.last, 'fullscreen=true in sight');
      expect(window.frame, elsewhere);
    }, variant: _windows);

    testWidgets('is left to whoever shows it to be minimised', (tester) async {
      final done = await show(tester, at(elsewhere, isMinimized: true));
      expect(done, isNot(contains(startsWith('minimize'))));
    }, variant: _windows);

    testWidgets('stays in the middle where its screen is gone', (tester) async {
      var done = await show(tester, at(elsewhere), isOnScreen: false);
      expect(window.frame, _frame);
      expect(done.first, 'show');

      done = await show(tester, at(null, maximized: true));
      expect(places, isEmpty);
      expect(done.first, 'maximize');
    }, variant: _windows);

    testWidgets('is on its screen in Full screen mode, which the start fills', (
      tester,
    ) async {
      fullScreenModeActive.value = true;
      addTearDown(() => fullScreenModeActive.value = false);
      final stand = at(elsewhere, maximized: true, fullscreen: true);
      expect(await show(tester, stand), [
        'setBounds',
        'show',
        'focus in sight',
      ]);
    }, variant: _windows);
  });

  test('the runner says and hears the same words', () {
    final runner = [
      for (final name in ['graphics_loss.cpp', 'graphics_loss.h'])
        File('windows/runner/$name').readAsStringSync(),
    ].join();
    for (final word in [
      graphicsLossChannel.name,
      'lost',
      'wasStartedAgain',
      'isOnScreen',
    ]) {
      expect(runner, contains('"$word"'));
    }
    expect(
      File('windows/runner/CMakeLists.txt').readAsStringSync(),
      contains('"graphics_loss.cpp"'),
    );
  });
}
