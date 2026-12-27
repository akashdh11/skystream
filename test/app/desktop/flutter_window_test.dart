// The app's window on a computer with two screens of different scales. Neither
// virtual machine has a second screen, so this stands in for Windows: a window
// that comes to a screen with another scale is made larger or smaller by it
// (WM_DPICHANGED, windows/runner/win32_window.cpp), and Flutter hears of the new
// scale a moment later.
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/app/desktop/flutter_window.dart';
import 'package:skystream/common/desktop/full_screen_window.dart'
    show fullScreenWindow;

const _channel = MethodChannel('window_manager');

/// Full HD at 100 %, and to its left a bigger one at 150 %, a little higher.
const _screens = [
  (x: 0, y: 0, width: 1920, height: 1080, scale: 1.0),
  (x: -2560, y: -200, width: 2560, height: 1440, scale: 1.5),
];

const _onFirst = WindowFrame(x: 320, y: 156, width: 1280, height: 720);
const _onSecond = WindowFrame(x: -2000, y: 101, width: 1601, height: 901);

/// Said with its numbers, for whoever reads a failure.
String _said(WindowFrame? it) =>
    it == null ? 'nowhere' : '${it.width}x${it.height}+${it.x}+${it.y}';

void main() {
  late _Windows windows;
  late FlutterWindow app;

  void setUpWith(WidgetTester tester, {required bool resizesHidden}) {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    windows = _Windows(resizesHidden: resizesHidden);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      windows.answer,
    );
    app = FlutterWindow(scaleOf: () => windows.scaleOfFlutter);
  }

  Future<void> tearDownWith(WidgetTester tester) async {
    app.dispose();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      null,
    );
    debugDefaultTargetPlatformOverride = null;
  }

  Future<T> wait<T>(WidgetTester tester, Future<T> Function() work) async {
    late T result;
    var isOver = false;
    final running = work().then((value) {
      result = value;
      isOver = true;
    });
    for (var i = 0; i < 200 && !isOver; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(isOver, true, reason: 'It never ended.');
    await running;
    return result;
  }

  // Whether Windows tells a hidden window of its new screen at once or only as
  // it shows makes no difference to the viewer.
  for (final resizesHidden in [true, false]) {
    final when = resizesHidden ? 'at once' : 'as it shows';

    testWidgets(
      'it follows the film to a screen with another scale, resized $when',
      (tester) async {
        setUpWith(tester, resizesHidden: resizesHidden);
        final before = await wait(tester, app.stand);
        expect(_said(before.frame), _said(_onFirst));

        await wait(tester, app.hide);
        await wait(
          tester,
          () =>
              app.show((frame: _onSecond, fullscreen: false, maximized: false)),
        );
        expect(windows.isVisible, true);
        expect(_said(windows.frame), _said(_onSecond));
        expect(app.scale, 1.5);
        // What it says of itself is what the next film is given.
        expect(_said((await wait(tester, app.stand)).frame), _said(_onSecond));

        // And back again with the film after that.
        await wait(tester, app.hide);
        await wait(
          tester,
          () =>
              app.show((frame: _onFirst, fullscreen: false, maximized: false)),
        );
        expect(_said(windows.frame), _said(_onFirst));
        expect(app.scale, 1);
        await tearDownWith(tester);
      },
    );
  }

  testWidgets('one that stays on its screen is placed once', (tester) async {
    setUpWith(tester, resizesHidden: true);
    await wait(tester, app.stand);
    await wait(tester, app.hide);
    const moved = WindowFrame(x: 40, y: 60, width: 1000, height: 600);
    await wait(
      tester,
      () => app.show((frame: moved, fullscreen: false, maximized: false)),
    );
    expect(_said(windows.frame), _said(moved));
    expect(windows.timesPlaced, 1);
    await tearDownWith(tester);
  });

  // Windows says nothing of it by itself, and the title bar would stay away.
  testWidgets(
    'when the film left full screen, whoever follows the app\'s window hears of it',
    (tester) async {
      setUpWith(tester, resizesHidden: true);
      windows.fullscreen = true;
      final heard = <bool>[];
      void hear() => heard.add(windows.fullscreen);
      fullScreenWindow.addListener(hear);
      await wait(tester, app.hide);
      await wait(
        tester,
        () => app.show((frame: _onFirst, fullscreen: false, maximized: false)),
      );
      fullScreenWindow.removeListener(hear);
      expect(heard, [false]);
      expect(_said(windows.frame), _said(_onFirst));
      await tearDownWith(tester);
    },
  );
}

/// One window and [_screens], as far as `window_manager` asks for them.
final class _Windows {
  _Windows({required this.resizesHidden});

  final bool resizesHidden;

  WindowFrame frame = _onFirst;
  bool isVisible = true;
  bool fullscreen = false;
  int timesPlaced = 0;

  /// The scale it was made for last, and the one that Flutter knows. The plugin
  /// multiplies with the second what the app has divided by it.
  double _scale = 1;
  double scaleOfFlutter = 1;

  Future<Object?> answer(MethodCall call) async {
    switch (call.method) {
      case 'isVisible':
        return isVisible;
      case 'isMinimized' || 'isMaximized':
        return false;
      case 'isFullScreen':
        return fullscreen;
      case 'setFullScreen':
        fullscreen =
            (call.arguments as Map<Object?, Object?>)['isFullScreen']! as bool;
      case 'hide':
        isVisible = false;
      case 'show':
        isVisible = true;
        _resize();
      case 'getBounds':
        return {
          'x': frame.x / scaleOfFlutter,
          'y': frame.y / scaleOfFlutter,
          'width': frame.width / scaleOfFlutter,
          'height': frame.height / scaleOfFlutter,
        };
      case 'setBounds':
        timesPlaced++;
        int pixels(String name) =>
            ((call.arguments as Map)[name] as double) * scaleOfFlutter ~/ 1;
        frame = WindowFrame(
          x: pixels('x'),
          y: pixels('y'),
          width: pixels('width'),
          height: pixels('height'),
        );
        if (isVisible || resizesHidden) _resize();
    }
    return null;
  }

  void _resize() {
    final x = frame.x + frame.width ~/ 2;
    final y = frame.y + frame.height ~/ 2;
    final scale = _screens
        .firstWhere(
          (it) =>
              x >= it.x &&
              x < it.x + it.width &&
              y >= it.y &&
              y < it.y + it.height,
        )
        .scale;
    if (scale == _scale) return;
    final by = scale / _scale;
    _scale = scale;
    frame = WindowFrame(
      x: frame.x,
      y: frame.y,
      width: (frame.width * by).round(),
      height: (frame.height * by).round(),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 20),
      () => scaleOfFlutter = scale,
    );
  }
}
