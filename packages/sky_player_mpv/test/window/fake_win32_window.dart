import 'package:sky_player_mpv/src/ffi/win32_window.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// A Windows that writes down what it is asked to do.
final class FakeWin32Window implements Win32Window {
  /// Each call in order, such as `hide 42`.
  final calls = <String>[];

  /// Where each window is, or goes back to from being maximised or minimised,
  /// its frame included. One that is not in here doesn't exist.
  final frames = <int, WindowFrame>{};

  /// Whether a window that is to move is still on its way.
  bool isSlow = false;

  @override
  bool isWindows11 = true;

  /// The monitors in Windows' own order. At first one, full HD, with the taskbar
  /// at the bottom.
  List<Win32Monitor> screens = const [
    Win32Monitor(
      area: WindowFrame(x: 0, y: 0, width: 1920, height: 1080),
      workArea: WindowFrame(x: 0, y: 0, width: 1920, height: 1032),
      borders: (left: 8, top: 31, right: 8, bottom: 8),
    ),
  ];

  @override
  List<Win32Monitor> monitors() => screens;

  @override
  WindowFrame? frameOf(int window) => frames[window];

  /// The windows that nobody can see yet.
  final cloaked = <int>{};

  @override
  bool isCloaked(int window) => cloaked.contains(window);

  @override
  void hide(int window) => calls.add('hide $window');

  @override
  void place(int window, WindowFrame frame) {
    calls.add('place $window ${words(frame)}');
    if (!isSlow) frames[window] = frame;
  }

  @override
  void focus(int window) => calls.add('focus $window');

  @override
  void setIcon(int window, int resource) => calls.add('icon $window $resource');

  @override
  void setEdge(int window, int rgb) =>
      calls.add('edge $window ${rgb.toRadixString(16)}');
}

/// A frame as mpv would write it.
String words(WindowFrame frame) =>
    '${frame.width}x${frame.height}+${frame.x}+${frame.y}';
