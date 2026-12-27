import 'dart:async';
import 'dart:ui';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/app/desktop/two_windows.dart';

/// The first twenty are `packages/sky_player_mpv/example`'s own, as they are.
void main() {
  const place = WindowFrame(x: 100, y: 50, width: 1280, height: 720);
  const moved = WindowFrame(x: 300, y: 80, width: 960, height: 540);
  late _FakeAppWindow app;
  late FakePlayerEngine engine;
  late TwoWindows windows;
  final errors = <Object>[];

  FakeEngineWindow player() => engine.window!;

  void setTwoWindows(
    WindowSystem system, {
    Duration growsFor = Duration.zero,
  }) => windows = TwoWindows(
    app,
    engine,
    system: system,
    onError: errors.add,
    growsFor: growsFor,
  );

  setUp(() {
    app = _FakeAppWindow((frame: place, fullscreen: false, maximized: false));
    engine = FakePlayerEngine(
      capabilities: FakePlayerEngine.everything.copyWith(
        ownsWindow: true,
        controlsDrawnByEngine: true,
      ),
    );
    errors.clear();
    setTwoWindows(WindowSystem.windows);
  });

  tearDown(() async {
    // Not awaited: one of the players here hangs.
    unawaited(windows.leave());
    await pumpEventQueue();
    await engine.dispose();
    expect(errors, isEmpty);
  });

  Future<void> open() => engine.open(
    RemoteSource(
      uri: Uri.https('example.org', 'film.mp4'),
      mediaType: MediaType.progressive,
    ),
    budget: const BufferBudget(
      maxBytes: 1 << 20,
      minBuffer: Duration(seconds: 15),
      maxBuffer: Duration(seconds: 30),
      startBuffer: Duration(seconds: 1),
      afterRebuffer: Duration(seconds: 2),
      backBuffer: Duration.zero,
      diskCacheBytes: 0,
    ),
  );

  /// Opens a film and lets its picture come.
  Future<void> play() async {
    await windows.begin(title: 'A film');
    await open();
    engine.becomeReady(duration: const Duration(minutes: 1));
    await pumpEventQueue();
  }

  test('the player comes up where the app is, and the app goes', () async {
    await windows.begin(title: 'A film');
    expect(player().calls, contains(startsWith('place:frame=100,50,1280x720')));
    await pumpEventQueue();
    expect(app.calls, isEmpty, reason: 'nothing is up yet');
    await play();
    expect(app.calls, ['hide']);
  });

  test('a film that never starts leaves the app where it is', () async {
    await windows.begin(title: 'A film');
    await open();
    engine.fail(FailureKind.network);
    await pumpEventQueue();
    await windows.leave();
    expect(app.calls, isEmpty);
  });

  test('the app is back before the player goes, where that was', () async {
    await play();
    await player().place(frame: moved);
    app.onShow = () => expect(player().isVisible, isTrue);
    await windows.leave();
    expect(app.calls, ['hide', 'show']);
    expect(app.now.frame, moved);
    expect(player().isVisible, isFalse);
  });

  test('a player that is lost brings the app back by itself', () async {
    await play();
    player().lose();
    await pumpEventQueue();
    expect(app.calls, ['hide', 'show']);
    expect(app.shown.frame, isNull, reason: 'it stays where it was');
  });

  test('one that goes without a word is noticed', () async {
    final silent = _SilentEngine();
    windows = TwoWindows(
      app,
      silent,
      system: WindowSystem.windows,
      onError: errors.add,
      growsFor: Duration.zero,
      every: const Duration(milliseconds: 5),
    );
    await windows.begin(title: 'A film');
    silent.window.isVisible = true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(app.calls, ['hide']);
    silent.window.isVisible = false;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(app.calls, ['hide', 'show']);
  });

  test('maximized comes along both ways', () async {
    app.now = (frame: place, fullscreen: false, maximized: true);
    await play();
    expect(player().isMaximized, isTrue);
    await windows.leave();
    expect(app.now.maximized, isTrue);
  });

  test('full screen chosen for the film ends with it', () async {
    await play();
    player().change(fullscreen: true);
    await windows.leave();
    expect(app.now.fullscreen, isFalse);
  });

  test('full screen left in the player is left in the app', () async {
    app.now = (frame: place, fullscreen: true, maximized: false);
    await play();
    expect(player().isFullscreen, isTrue);
    player().change(fullscreen: false);
    await windows.leave();
    expect(app.now.fullscreen, isFalse);
  });

  test('Linux tells the size only, in its own scale', () async {
    app.scale = 2;
    setTwoWindows(WindowSystem.wayland);
    player().tellsFrame = false;
    await play();
    engine.osd!
      ..resize(const Size(1500, 1000))
      ..rescale(1.25);
    await windows.leave();
    expect(
      app.now.frame,
      const WindowFrame(x: 100, y: 50, width: 2400, height: 1600),
    );
  });

  test('a player that hangs keeps nobody waiting', () async {
    final hanging = _SilentEngine();
    windows = TwoWindows(
      app,
      hanging,
      system: WindowSystem.windows,
      onError: errors.add,
      growsFor: Duration.zero,
      every: const Duration(milliseconds: 5),
    );
    await windows.begin(title: 'A film');
    hanging.window
      ..isVisible = true
      ..hangs = true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    unawaited(windows.leave());
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(app.calls, ['hide', 'show']);
  });

  test('the app comes back at the second try too', () async {
    windows = TwoWindows(
      app,
      engine,
      system: WindowSystem.windows,
      onError: errors.add,
      growsFor: Duration.zero,
      every: const Duration(milliseconds: 5),
    );
    await play();
    var tries = 0;
    app.onShow = () {
      if (++tries == 1) throw StateError('not now');
    };
    await windows.leave();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(errors.single, isA<StateError>());
    expect(app.calls, ['hide', 'show', 'show']);
    errors.clear();
  });

  test('a film opened while the last one goes away has its window', () async {
    await play();
    unawaited(windows.leave());
    await play();
    expect(app.calls, ['hide', 'show', 'hide']);
    expect(player().isVisible, isTrue);
  });

  test('leaving while the app is still going brings it back', () async {
    final gone = Completer<void>();
    app.goes = gone.future;
    await play();
    final left = windows.leave();
    await pumpEventQueue();
    gone.complete();
    await left;
    expect(app.calls, ['hide', 'show']);
  });

  test('an app that fails while it hides is shown all the same', () async {
    app.goes = Future<void>.error(StateError('half gone'))..ignore();
    await play();
    expect(errors.single, isA<StateError>());
    errors.clear();
    await windows.leave();
    expect(app.calls, ['hide', 'show']);
  });

  test('one that is moved at the last moment comes back as it was', () async {
    await windows.begin(title: 'A film');
    await open();
    app.now = (frame: moved, fullscreen: true, maximized: false);
    engine.becomeReady(duration: const Duration(minutes: 1));
    await pumpEventQueue();
    expect(await player().frame(), moved);
    expect(player().isFullscreen, isTrue);
    await windows.leave();
    expect(app.now, (frame: moved, fullscreen: true, maximized: false));
  });

  test('a film after a lost player comes up where the app is', () async {
    await play();
    await player().place(frame: moved);
    player().lose();
    await pumpEventQueue();
    await windows.begin(title: 'The next film');
    expect(
      player().calls.lastWhere((it) => it.contains('frame=')),
      contains('frame=${_words(app.now.frame!)}'),
    );
  });

  test('a film opened while the app still comes back waits for it', () async {
    await play();
    final shown = Completer<void>();
    app.comes = shown.future;
    final left = windows.leave();
    await pumpEventQueue();
    app.calls.clear();
    final begun = windows.begin(title: 'The next film');
    await pumpEventQueue();
    expect(player().isVisible, isTrue);
    shown.complete();
    await left;
    await begun;
    expect(app.calls, isEmpty, reason: 'it stays until the next picture');
    expect(player().isVisible, isFalse);
  });

  test('a player that fails to hide holds up no film', () async {
    final silent = _SilentEngine()..window.fails = true;
    windows = TwoWindows(
      app,
      silent,
      system: WindowSystem.windows,
      onError: errors.add,
    );
    await windows.begin(title: 'A film');
    await windows.leave();
    expect(errors.single, isA<StateError>());
    errors.clear();
    silent.window.fails = false;
    expect(await windows.begin(title: 'The next film'), isTrue);
  });

  test('leaving before it has begun ends it', () async {
    final begun = windows.begin(title: 'A film');
    await windows.leave();
    expect(await begun, isFalse);
    expect(windows.takesPlace, isFalse);
  });

  test(
    'an app that moves while the film opens takes the player along',
    () async {
      windows = TwoWindows(
        app,
        engine,
        system: WindowSystem.windows,
        onError: errors.add,
        growsFor: Duration.zero,
        every: const Duration(milliseconds: 5),
      );
      await windows.begin(title: 'A film');
      await open();
      app.now = (frame: moved, fullscreen: false, maximized: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      engine.becomeReady(duration: const Duration(minutes: 1));
      await pumpEventQueue();
      expect(await player().frame(), moved);
      expect(player().isMaximized, isTrue);
      expect(
        player().calls.where((it) => it.contains('frame=')),
        hasLength(2),
        reason: 'only when something has changed',
      );
    },
  );

  // What the app's version does beyond the example's.

  test('full screen chosen for the film waits for it in a question', () async {
    await play();
    player().change(fullscreen: true);
    await windows.leave();
    expect(app.now.fullscreen, isFalse, reason: 'the question is in a window');
    await play();
    expect(player().isFullscreen, isTrue);
    // Whoever left it since wanted to.
    player().change(fullscreen: false);
    await windows.leave();
    await play();
    expect(player().isFullscreen, isFalse);
  });

  test('and after a crash', () async {
    await play();
    player().change(fullscreen: true);
    player().lose();
    await pumpEventQueue();
    await play();
    expect(player().isFullscreen, isTrue);
  });

  test('leaving at the last moment of a begin ends it too', () async {
    await play();
    // Another film, in the window that is up.
    final begun = windows.begin(title: 'The next film');
    await Future<void>.value();
    await Future<void>.value();
    final left = windows.leave();
    expect(await begun, isFalse);
    await left;
    expect(app.calls, ['hide', 'show']);
  });

  test('a film without its place opens all the same, and its app comes '
      'back', () async {
    app.fails = true;
    expect(await windows.begin(title: 'A film'), isTrue);
    await open();
    engine.becomeReady(duration: const Duration(minutes: 1));
    await pumpEventQueue();
    expect(app.calls, isEmpty, reason: 'both windows, rather than none');
    expect(errors, isNotEmpty);
    errors.clear();
    app.fails = false;
    await windows.leave();
    expect(player().isVisible, isFalse);
  });

  test('the player waits for the second try to bring the app back', () async {
    await play();
    final playerWasUp = <bool>[];
    app.onShow = () {
      playerWasUp.add(player().isVisible);
      if (playerWasUp.length == 1) throw StateError('not now');
    };
    await windows.leave();
    expect(playerWasUp, [true, true]);
    expect(errors.single, isA<StateError>());
    errors.clear();
  });

  /// Its window fills the screen, for a film whose picture has just come.
  Future<void> playMaximized() async {
    app.now = (frame: place, fullscreen: false, maximized: true);
    await play();
  }

  const growsFor = Duration(milliseconds: 300);

  test('the app stays until Windows has the player in its full size', () {
    fakeAsync((async) {
      setTwoWindows(WindowSystem.windows, growsFor: growsFor);
      unawaited(playMaximized());
      async.elapse(const Duration(milliseconds: 250));
      expect(player().isVisible, isTrue);
      expect(app.calls, isEmpty, reason: 'the desktop would show around it');
      async.elapse(const Duration(milliseconds: 100));
      expect(app.calls, ['hide']);
    });
  });

  test('a player that goes again meanwhile leaves the app alone', () {
    fakeAsync((async) {
      setTwoWindows(WindowSystem.windows, growsFor: growsFor);
      unawaited(playMaximized());
      async.elapse(const Duration(milliseconds: 100));
      unawaited(windows.leave());
      async.elapse(const Duration(seconds: 1));
      expect(app.calls, isEmpty);
      expect(player().isVisible, isFalse);
    });
  });

  test('Linux has the app gone at once', () {
    fakeAsync((async) {
      setTwoWindows(WindowSystem.wayland, growsFor: growsFor);
      unawaited(playMaximized());
      async.elapse(Duration.zero);
      expect(app.calls, ['hide']);
    });
  });

  test('an app left before it has gone stays', () async {
    await windows.begin(title: 'A film');
    await open();
    final told = Completer<void>();
    app.tells = told.future;
    engine.becomeReady(duration: const Duration(minutes: 1));
    await pumpEventQueue();
    final left = windows.leave();
    told.complete();
    await left;
    expect(app.calls, isEmpty);
  });

  group('closed by the viewer, the app', () {
    test('ends, and its window stays away', () async {
      await play();
      app.calls.clear();
      final closes = windows.closeApp();
      await pumpEventQueue();
      expect(await closes, isTrue);
      expect(app.calls, ['close']);
      expect(player().isVisible, isFalse);
    });

    test('is asked once', () async {
      final ends = Completer<bool>();
      app.ends = () => ends.future;
      await play();
      app.calls.clear();
      final both = Future.wait([windows.closeApp(), windows.closeApp()]);
      await pumpEventQueue();
      ends.complete(true);
      expect(await both, [true, true]);
      expect(app.calls, ['close']);
    });

    for (final (name, ends) in <(String, Future<bool> Function())>[
      ('is kept', () async => false),
      ("can't be asked", () async => throw StateError('no answer')),
    ]) {
      test('comes back where it $name', () async {
        app.ends = ends;
        await play();
        app.calls.clear();
        expect(await windows.closeApp(), isFalse);
        expect(app.calls, ['close', 'show']);
        expect(windows.isAppAway.value, isFalse);
        expect(player().isVisible, isFalse);
        expect(errors, hasLength(name == 'is kept' ? 0 : 1));
        errors.clear();
      });
    }

    test('ends too while the film is still on its way', () async {
      await windows.begin(title: 'A film');
      await open();
      expect(await windows.closeApp(), isTrue);
      engine.becomeReady(duration: const Duration(minutes: 1));
      await pumpEventQueue();
      expect(app.calls, ['close']);
    });
  });
}

/// Says nothing about its window, and can hang.
final class _SilentEngine implements PlayerEngine {
  @override
  final _SilentWindow window = _SilentWindow();

  @override
  Stream<PlayerSnapshot> get snapshots => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final class _SilentWindow implements EngineWindow {
  bool hangs = false;
  bool fails = false;

  @override
  bool isVisible = false;

  @override
  bool get isMaximized => false;

  @override
  bool get isFullscreen => false;

  @override
  Stream<EngineWindowEvent> get events => const Stream.empty();

  @override
  Future<void> place({
    WindowFrame? frame,
    bool? fullscreen,
    bool? maximized,
    String? title,
  }) async {}

  @override
  Future<void> setStayOnTop(bool enabled) async {}

  @override
  Future<WindowFrame?> frame() =>
      hangs ? Completer<WindowFrame?>().future : Future.value();

  @override
  Future<void> hide() => hangs
      ? Completer<void>().future
      : fails
      ? Future.error(StateError('stuck'))
      : Future.value();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _FakeAppWindow implements AppWindow {
  _FakeAppWindow(this.now);

  WindowStand now;

  /// As it was asked for last.
  late WindowStand shown;
  final calls = <String>[];
  void Function()? onShow;

  /// Until then it is on its way out, or back.
  Future<void>? goes;
  Future<void>? comes;

  @override
  double scale = 1;

  /// Until then it doesn't say how it stands, and when it [fails], never.
  Future<void>? tells;
  bool fails = false;

  @override
  Future<WindowStand> stand() async {
    if (fails) throw StateError('no answer');
    await tells;
    return now;
  }

  @override
  Future<bool> staysOnTop() async => false;

  @override
  final ValueNotifier<bool> onTop = ValueNotifier(false);

  @override
  Future<void> toggleOnTop() async => onTop.value = !onTop.value;

  /// What it answers when it is asked to end the app.
  Future<bool> Function() ends = () async => true;

  @override
  Future<bool> close() {
    calls.add('close');
    return ends();
  }

  @override
  Future<void> hide() async {
    calls.add('hide');
    await goes;
  }

  @override
  Future<void> show(WindowStand stand) async {
    calls.add('show');
    shown = stand;
    onShow?.call();
    await comes;
    now = (
      frame: stand.frame ?? now.frame,
      fullscreen: stand.fullscreen,
      maximized: stand.maximized,
    );
  }
}

String _words(WindowFrame it) => '${it.x},${it.y},${it.width}x${it.height}';
