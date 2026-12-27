/// Asks the real Windows, so it runs only there.
@TestOn('windows')
library;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/win32_window.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const _place = WindowFrame(x: 200, y: 150, width: 640, height: 480);

void main() {
  final windows = User32Window();

  // As in the app: one pixel here is one of the screen.
  setUpAll(() => _setThreadDpiAwarenessContext(-4 /* PER_MONITOR_AWARE_V2 */));

  // Windows counts the place of a maximised or minimised window from where the
  // taskbar ends. In Windows 11 it is always at the bottom, but the bars of
  // other programs are not.
  for (final (side, left, top) in const [
    ('at the bottom', 0, 0),
    ('on the left', 62, 0),
    ('at the top', 0, 48),
  ]) {
    test('a window is where it was put, or goes back there: the taskbar '
        '$side', () {
      _withTaskbar(left: left, top: top, () {
        expect([
          for (final Win32Monitor(:area, :workArea) in windows.monitors())
            (workArea.x - area.x, workArea.y - area.y),
        ], contains((left, top)));
        _withWindow((window) {
          windows.place(window, _place);
          expect(windows.frameOf(window), _place);
          for (final command in [
            3 /* SW_SHOWMAXIMIZED */,
            2 /* SW_SHOWMINIMIZED */,
          ]) {
            _showWindow(window, command);
            expect(windows.frameOf(window), _place);
          }
        });
      });
    });
  }

  test('a cloaked window is known as one', () {
    _withWindow((window) {
      expect(windows.isCloaked(window), false);
      _showWindow(window, 5 /* SW_SHOW */);
      for (final value in [1, 0]) {
        _cloak(window, value);
        expect(windows.isCloaked(window), value == 1);
      }
    });
    expect(windows.isCloaked(0), false);
  });

  // mpv is told how big the content is, so these decide how big its window gets.
  test('the borders are those of a real window', () {
    _withWindow((window) {
      windows.place(window, _place);
      final Win32Monitor(
        borders: (:left, :top, :right, :bottom),
        :line,
      ) = windows.monitors().firstWhere(
        (monitor) => (monitor.area.x, monitor.area.y) == (0, 0),
      );
      expect(
        _contentOf(window),
        WindowFrame(
          x: _place.x + left,
          y: _place.y + top,
          width: _place.width - left - right,
          height: _place.height - top - bottom,
        ),
      );
      // Nor is all of them to be seen.
      expect(
        _seenOf(window),
        WindowFrame(
          x: _place.x + left - line,
          y: _place.y,
          width: _place.width - left - right + 2 * line,
          height: _place.height - bottom + line,
        ),
      );
    });
  });

  test('hide takes it off the screen, and one that has gone is no mistake', () {
    final window = _withWindow((window) {
      expect(_isWindowVisible(window), isNot(0));
      windows.hide(window);
      _handleMessages();
      expect(_isWindowVisible(window), 0);
      return window;
    });
    expect(windows.frameOf(window), isNull);
    windows
      ..hide(window)
      ..place(window, _place)
      ..focus(window)
      ..setIcon(window, 101)
      ..setEdge(window, 0x2E2E2E);
  });

  test('it knows Windows 11', () {
    final build = RegExp(r'Build (\d+)')
        .firstMatch(Platform.operatingSystemVersion)![1]!;
    expect(windows.isWindows11, int.parse(build) >= 22000);
  });
}

/// Calls [body] with a window that has the frame mpv's window has.
T _withWindow<T>(T Function(int window) body) => using((arena) {
  final window = _createWindow(
    0,
    'STATIC'.toNativeUtf16(allocator: arena),
    'A test'.toNativeUtf16(allocator: arena),
    0x10CF0000, // WS_VISIBLE | WS_OVERLAPPEDWINDOW
    100,
    100,
    500,
    400,
    0,
    0,
    0,
    nullptr,
  );
  expect(window, isNot(0), reason: 'Windows gives no window');
  try {
    _showWindow(window, 1 /* SW_SHOWNORMAL */);
    return body(window);
  } finally {
    _destroyWindow(window);
  }
});

/// Calls [body] while the work area of the first monitor begins [left] and [top]
/// pixels from its corner, as with a taskbar there.
void _withTaskbar(
  void Function() body, {
  required int left,
  required int top,
}) => using((arena) {
  const get = 0x30, set = 0x2F; // SPI_GETWORKAREA, SPI_SETWORKAREA
  final before = arena<Win32Rect>();
  _systemParametersInfo(get, 0, before, 0);
  final during = arena<Win32Rect>()
    ..ref.left = left
    ..ref.top = top
    ..ref.right = before.ref.right
    ..ref.bottom = before.ref.bottom;
  try {
    _systemParametersInfo(set, 0, during, 0);
    body();
  } finally {
    _systemParametersInfo(set, 0, before, 0);
  }
});

/// Where a window's content is on the desktop.
WindowFrame _contentOf(int window) => using((arena) {
  final content = arena<Win32Rect>();
  _getClientRect(window, content);
  _mapWindowPoints(window, 0, content, 2);
  return content.ref.frame;
});

/// What the viewer sees of a window.
WindowFrame _seenOf(int window) => using((arena) {
  final seen = arena<Win32Rect>();
  _dwmGetWindowAttribute(
    window,
    9 /* DWMWA_EXTENDED_FRAME_BOUNDS */,
    seen,
    sizeOf<Win32Rect>(),
  );
  return seen.ref.frame;
});

/// Has this thread do what was asked of its windows.
void _handleMessages() => using((arena) {
  final message = arena<Uint8>(48); // MSG
  for (var i = 0; i < 1000; i++) {
    if (_peekMessage(message, 0, 0, 0, 1 /* PM_REMOVE */) == 0) return;
    _dispatchMessage(message);
  }
});

final _user32 = DynamicLibrary.open('user32.dll');

final _dwmGetWindowAttribute = DynamicLibrary.open('dwmapi.dll')
    .lookupFunction<
      Int32 Function(IntPtr, Uint32, Pointer<Win32Rect>, Uint32),
      int Function(int, int, Pointer<Win32Rect>, int)
    >('DwmGetWindowAttribute');

final _setThreadDpiAwarenessContext = _user32
    .lookupFunction<IntPtr Function(IntPtr context), int Function(int context)>(
      'SetThreadDpiAwarenessContext',
    );

final _createWindow = _user32
    .lookupFunction<
      IntPtr Function(
        Uint32 extendedStyle,
        Pointer<Utf16> kind,
        Pointer<Utf16> title,
        Uint32 style,
        Int32 x,
        Int32 y,
        Int32 width,
        Int32 height,
        IntPtr parent,
        IntPtr menu,
        IntPtr module,
        Pointer<Void> data,
      ),
      int Function(
        int extendedStyle,
        Pointer<Utf16> kind,
        Pointer<Utf16> title,
        int style,
        int x,
        int y,
        int width,
        int height,
        int parent,
        int menu,
        int module,
        Pointer<Void> data,
      )
    >('CreateWindowExW');

final _destroyWindow = _user32
    .lookupFunction<Int32 Function(IntPtr window), int Function(int window)>(
      'DestroyWindow',
    );

final _showWindow = _user32
    .lookupFunction<
      Int32 Function(IntPtr window, Int32 command),
      int Function(int window, int command)
    >('ShowWindow');

/// As mpv does it: DWMWA_CLOAK.
void _cloak(int window, int value) => using((arena) {
  final on = arena<Int32>()..value = value;
  expect(_setWindowAttribute(window, 13, on, 4), 0);
});

final _setWindowAttribute = DynamicLibrary.open('dwmapi.dll')
    .lookupFunction<
      Int32 Function(IntPtr, Uint32, Pointer<Int32>, Uint32),
      int Function(int, int, Pointer<Int32>, int)
    >('DwmSetWindowAttribute');

final _isWindowVisible = _user32
    .lookupFunction<Int32 Function(IntPtr window), int Function(int window)>(
      'IsWindowVisible',
    );

final _getClientRect = _user32
    .lookupFunction<
      Int32 Function(IntPtr window, Pointer<Win32Rect> content),
      int Function(int window, Pointer<Win32Rect> content)
    >('GetClientRect');

final _mapWindowPoints = _user32
    .lookupFunction<
      Int32 Function(
        IntPtr from,
        IntPtr to,
        Pointer<Win32Rect> points,
        Uint32 count,
      ),
      int Function(int from, int to, Pointer<Win32Rect> points, int count)
    >('MapWindowPoints');

final _systemParametersInfo = _user32
    .lookupFunction<
      Int32 Function(
        Uint32 action,
        Uint32 number,
        Pointer<Win32Rect> area,
        Uint32 flags,
      ),
      int Function(int action, int number, Pointer<Win32Rect> area, int flags)
    >('SystemParametersInfoW');

final _peekMessage = _user32
    .lookupFunction<
      Int32 Function(
        Pointer<Uint8> message,
        IntPtr window,
        Uint32 first,
        Uint32 last,
        Uint32 flags,
      ),
      int Function(
        Pointer<Uint8> message,
        int window,
        int first,
        int last,
        int flags,
      )
    >('PeekMessageW');

final _dispatchMessage = _user32
    .lookupFunction<
      IntPtr Function(Pointer<Uint8> message),
      int Function(Pointer<Uint8> message)
    >('DispatchMessageW');
