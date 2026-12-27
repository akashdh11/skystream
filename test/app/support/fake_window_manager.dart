import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show WindowFrame;

/// The app's window as `window_manager` 0.5.2 answers for it, at its channel.
/// It counts in the screen's pixels and answers in logical ones by the scale it
/// is told, and cuts fractions off as the plugin does on Windows. While it is
/// hidden it says that it is none of maximized, minimized or in full screen, as
/// GTK does.
class FakeWindowManager {
  /// On [linux] the embedder says `hidden` of a hidden window, on Windows
  /// `inactive`.
  FakeWindowManager({this.linux = false});

  final bool linux;

  /// The changes it was asked for, in order. Questions aren't among them.
  final List<String> calls = [];

  /// Every call, questions too.
  int asked = 0;

  /// The calls it fails with an error, by their names.
  final Set<String> refuses = {};

  /// Is called with every change before it is made.
  void Function(String call)? onCall;

  /// Where it is, or goes back to while it fills the screen.
  WindowFrame frame = const WindowFrame(
    x: 100,
    y: 50,
    width: 1280,
    height: 720,
  );
  bool visible = true;
  bool minimized = false;
  bool maximized = false;
  bool fullscreen = false;
  bool onTop = false;

  /// The screen that it is on, and fills when it does.
  WindowFrame screen = const WindowFrame(x: 0, y: 0, width: 1920, height: 1080);
  static const _channel = MethodChannel('window_manager');

  static TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() => _messenger.setMockMethodCallHandler(_channel, _answer);

  static void remove() => _messenger.setMockMethodCallHandler(_channel, null);

  /// The system says what has become of the app.
  static Future<void> say(AppLifecycleState state) =>
      _messenger.handlePlatformMessage(
        SystemChannels.lifecycle.name,
        const StringCodec().encodeMessage('$state'),
        (_) {},
      );

  /// The viewer moves it, as its own frame: its listeners hear of it.
  Future<void> moveTo(WindowFrame to) {
    frame = to;
    return _messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(
        const MethodCall('onEvent', {'eventName': 'moved'}),
      ),
      (_) {},
    );
  }

  Future<Object?> _answer(MethodCall call) async {
    asked++;
    final told = (call.arguments as Map<Object?, Object?>?) ?? const {};
    switch (call.method) {
      case 'isVisible':
        return visible;
      case 'isMinimized':
        return visible && minimized;
      case 'isMaximized':
        return visible && maximized;
      case 'isFullScreen':
        return visible && fullscreen;
      case 'isAlwaysOnTop':
        return onTop;
      case 'getBounds':
        final ratio = told['devicePixelRatio']! as double;
        final it = visible && (maximized || fullscreen) ? screen : frame;
        return {
          'x': it.x / ratio,
          'y': it.y / ratio,
          'width': it.width / ratio,
          'height': it.height / ratio,
        };
    }
    final name = switch (call.method) {
      'setFullScreen' => 'fullscreen=${told['isFullScreen']}',
      'setAlwaysOnTop' => 'onTop=${told['isAlwaysOnTop']}',
      final method => method,
    };
    calls.add(name);
    onCall?.call(name);
    if (refuses.contains(call.method)) throw PlatformException(code: 'refused');
    switch (call.method) {
      case 'hide':
        visible = false;
        await say(
          linux ? AppLifecycleState.hidden : AppLifecycleState.inactive,
        );
      case 'show':
        visible = true;
        await say(AppLifecycleState.resumed);
      case 'restore':
        minimized = false;
      case 'maximize':
        maximized = true;
        // Windows shows a hidden one with it.
        if (!linux) visible = true;
      case 'unmaximize':
        maximized = false;
      case 'setFullScreen':
        fullscreen = told['isFullScreen']! as bool;
      case 'setAlwaysOnTop':
        onTop = told['isAlwaysOnTop']! as bool;
      case 'setBounds':
        final ratio = told['devicePixelRatio']! as double;
        int cut(String key) => ((told[key]! as double) * ratio).truncate();
        frame = WindowFrame(
          x: cut('x'),
          y: cut('y'),
          width: cut('width'),
          height: cut('height'),
        );
    }
    return null;
  }
}
