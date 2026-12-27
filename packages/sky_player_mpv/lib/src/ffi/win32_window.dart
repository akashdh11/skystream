import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// How far something reaches beyond the four sides of a rectangle, in physical
/// pixels.
typedef WindowEdges = ({int left, int top, int right, int bottom});

/// A monitor, in physical pixels of the whole desktop.
@immutable
final class Win32Monitor {
  const Win32Monitor({
    required this.area,
    required this.workArea,
    required this.borders,
    this.line = 1,
  });

  /// All of it.
  final WindowFrame area;

  /// What the taskbar leaves of it.
  final WindowFrame workArea;

  /// What Windows puts around the content of a window there, the title bar
  /// included. It goes by the monitor's scale.
  final WindowEdges borders;

  /// How thick the line is that can be seen of these. The rest of them is there
  /// for the viewer to take hold of.
  final int line;
}

/// What only Windows can do with mpv's window: mpv has no word for it, or no
/// longer answers.
///
/// The window belongs to a thread of mpv's own. No call here waits for that
/// thread, so an mpv that hangs doesn't take the app along. Nor is it a mistake
/// if the window has gone in the meantime.
abstract interface class Win32Window {
  /// The real one. It loads libraries of Windows.
  factory Win32Window() = User32Window;

  /// Whether this is Windows 11, where mpv builds its window differently.
  bool get isWindows11;

  /// The monitors, in the order in which mpv's `screen` counts them.
  List<Win32Monitor> monitors();

  /// Where a window is, or goes back to from being maximised or minimised, its
  /// invisible borders included. Null when there is no such window.
  WindowFrame? frameOf(int window);

  /// Whether the program keeps a window from the viewer, though it is there.
  bool isCloaked(int window);

  /// Takes a window off the screen.
  void hide(int window);

  /// Moves a window, its invisible borders included.
  void place(int window, WindowFrame frame);

  /// Brings a window to the front and gives it the keyboard. While the viewer
  /// works in another program, Windows only has its taskbar button blink.
  void focus(int window);

  /// Gives a window the icon with the number [resource] in the running program.
  void setIcon(int window, int resource);

  /// Gives the fine line round a window the colour [rgb], such as `0x2E2E2E`.
  /// Windows 11 draws one, and no other.
  void setEdge(int window, int rgb);
}

/// [Win32Window] on a real Windows, 10 or later.
final class User32Window implements Win32Window {
  /// [open] is for a test that brings its own Windows.
  User32Window([
    DynamicLibrary Function(String name) open = DynamicLibrary.open,
  ]) : this._(
         user32: open('user32.dll'),
         shcore: open('shcore.dll'),
         dwmapi: open('dwmapi.dll'),
         kernel32: open('kernel32.dll'),
         ntdll: open('ntdll.dll'),
       );

  User32Window._({
    required DynamicLibrary user32,
    required DynamicLibrary shcore,
    required DynamicLibrary dwmapi,
    required DynamicLibrary kernel32,
    required DynamicLibrary ntdll,
  }) : _enumDisplayMonitors = user32
           .lookupFunction<
             Int32 Function(
               IntPtr,
               Pointer<Win32Rect>,
               Pointer<NativeFunction<_OnMonitor>>,
               IntPtr,
             ),
             int Function(
               int,
               Pointer<Win32Rect>,
               Pointer<NativeFunction<_OnMonitor>>,
               int,
             )
           >('EnumDisplayMonitors'),
       _getMonitorInfo = user32
           .lookupFunction<
             Int32 Function(IntPtr, Pointer<Win32MonitorInfo>),
             int Function(int, Pointer<Win32MonitorInfo>)
           >('GetMonitorInfoW'),
       _adjustWindowRect = user32
           .lookupFunction<
             Int32 Function(Pointer<Win32Rect>, Uint32, Int32, Uint32, Uint32),
             int Function(Pointer<Win32Rect>, int, int, int, int)
           >('AdjustWindowRectExForDpi'),
       _getSystemMetrics = user32
           .lookupFunction<
             Int32 Function(Int32, Uint32),
             int Function(int, int)
           >('GetSystemMetricsForDpi'),
       _getDpiForWindow = user32
           .lookupFunction<Uint32 Function(IntPtr), int Function(int)>(
             'GetDpiForWindow',
           ),
       _getWindowRect = user32
           .lookupFunction<
             Int32 Function(IntPtr, Pointer<Win32Rect>),
             int Function(int, Pointer<Win32Rect>)
           >('GetWindowRect'),
       _getWindowPlacement = user32
           .lookupFunction<
             Int32 Function(IntPtr, Pointer<Win32WindowPlacement>),
             int Function(int, Pointer<Win32WindowPlacement>)
           >('GetWindowPlacement'),
       _monitorFromRect = user32
           .lookupFunction<
             IntPtr Function(Pointer<Win32Rect>, Uint32),
             int Function(Pointer<Win32Rect>, int)
           >('MonitorFromRect'),
       _showWindowAsync = user32
           .lookupFunction<
             Int32 Function(IntPtr, Int32),
             int Function(int, int)
           >('ShowWindowAsync'),
       _setWindowPos = user32
           .lookupFunction<
             Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
             int Function(int, int, int, int, int, int, int)
           >('SetWindowPos'),
       _setForegroundWindow = user32
           .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
             'SetForegroundWindow',
           ),
       _loadImage = user32
           .lookupFunction<
             IntPtr Function(IntPtr, IntPtr, Uint32, Int32, Int32, Uint32),
             int Function(int, int, int, int, int, int)
           >('LoadImageW'),
       _sendNotifyMessage = user32
           .lookupFunction<
             Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
             int Function(int, int, int, int)
           >('SendNotifyMessageW'),
       _getDpiForMonitor = shcore
           .lookupFunction<
             Int32 Function(IntPtr, Int32, Pointer<Uint32>, Pointer<Uint32>),
             int Function(int, int, Pointer<Uint32>, Pointer<Uint32>)
           >('GetDpiForMonitor'),
       _getWindowAttribute = dwmapi
           .lookupFunction<
             Int32 Function(IntPtr, Uint32, Pointer<Uint32>, Uint32),
             int Function(int, int, Pointer<Uint32>, int)
           >('DwmGetWindowAttribute'),
       _setWindowAttribute = dwmapi
           .lookupFunction<
             Int32 Function(IntPtr, Uint32, Pointer<Uint32>, Uint32),
             int Function(int, int, Pointer<Uint32>, int)
           >('DwmSetWindowAttribute'),
       _getModuleHandle = kernel32
           .lookupFunction<IntPtr Function(IntPtr), int Function(int)>(
             'GetModuleHandleW',
           ),
       _rtlGetVersion = ntdll
           .lookupFunction<
             Int32 Function(Pointer<Uint32>),
             int Function(Pointer<Uint32>)
           >('RtlGetVersion');

  final int Function(
    int dc,
    Pointer<Win32Rect> clip,
    Pointer<NativeFunction<_OnMonitor>> onMonitor,
    int data,
  )
  _enumDisplayMonitors;
  final int Function(int monitor, Pointer<Win32MonitorInfo> info)
  _getMonitorInfo;
  final int Function(
    Pointer<Win32Rect> rect,
    int style,
    int hasMenu,
    int extendedStyle,
    int dpi,
  )
  _adjustWindowRect;
  final int Function(int metric, int dpi) _getSystemMetrics;
  final int Function(int window) _getDpiForWindow;
  final int Function(int window, Pointer<Win32Rect> rect) _getWindowRect;
  final int Function(int window, Pointer<Win32WindowPlacement> placement)
  _getWindowPlacement;
  final int Function(Pointer<Win32Rect> rect, int otherwise) _monitorFromRect;
  final int Function(int window, int command) _showWindowAsync;
  final int Function(
    int window,
    int after,
    int x,
    int y,
    int width,
    int height,
    int flags,
  )
  _setWindowPos;
  final int Function(int window) _setForegroundWindow;
  final int Function(
    int module,
    int name,
    int type,
    int width,
    int height,
    int flags,
  )
  _loadImage;
  final int Function(int window, int message, int first, int second)
  _sendNotifyMessage;
  final int Function(
    int monitor,
    int type,
    Pointer<Uint32> x,
    Pointer<Uint32> y,
  )
  _getDpiForMonitor;
  final int Function(int window, int attribute, Pointer<Uint32> value, int size)
  _getWindowAttribute;
  final int Function(int window, int attribute, Pointer<Uint32> value, int size)
  _setWindowAttribute;
  final int Function(int name) _getModuleHandle;
  final int Function(Pointer<Uint32> version) _rtlGetVersion;

  /// The icons loaded so far. Windows draws from them for as long as a window
  /// has them, so they stay.
  static final _icons = <(int resource, int width, int height), int>{};

  @override
  late final bool isWindows11 = using((arena) {
    // OSVERSIONINFOW: its own size, major, minor and build number, and more.
    const size = 276;
    final version = arena<Uint32>(size ~/ sizeOf<Uint32>())..value = size;
    _rtlGetVersion(version);
    return version[3] >= 22000;
  });

  @override
  List<Win32Monitor> monitors() {
    final handles = <int>[];
    final onMonitor = NativeCallable<_OnMonitor>.isolateLocal((
      int monitor,
      int _,
      Pointer<Win32Rect> _,
      int _,
    ) {
      handles.add(monitor);
      return 1; // Go on.
    }, exceptionalReturn: 0);
    _enumDisplayMonitors(0, nullptr, onMonitor.nativeFunction, 0);
    onMonitor.close();
    return [for (final handle in handles) _monitor(handle)];
  }

  /// One that was unplugged this moment has no size.
  Win32MonitorInfo _infoOf(int monitor, Arena arena) {
    final info = arena<Win32MonitorInfo>()
      ..ref.size = sizeOf<Win32MonitorInfo>();
    _getMonitorInfo(monitor, info);
    return info.ref;
  }

  Win32Monitor _monitor(int handle) => using((arena) {
    final info = _infoOf(handle, arena);
    final dpi = arena<Uint32>();
    _getDpiForMonitor(handle, 0 /* MDT_EFFECTIVE_DPI */, dpi, arena<Uint32>());
    final around = arena<Win32Rect>();
    _adjustWindowRect(
      around,
      0xCF0000 /* WS_OVERLAPPEDWINDOW */,
      0,
      0,
      dpi.value,
    );
    return Win32Monitor(
      area: info.area.frame,
      workArea: info.workArea.frame,
      borders: (
        left: -around.ref.left,
        top: -around.ref.top,
        right: around.ref.right,
        bottom: around.ref.bottom,
      ),
      // As measured on Windows 11 at eight scales from 100 to 300 %. Windows 10
      // draws one pixel.
      line: isWindows11 ? (dpi.value + 48) ~/ 96 : 1,
    );
  });

  @override
  WindowFrame? frameOf(int window) => using((arena) {
    final placement = arena<Win32WindowPlacement>()
      ..ref.size = sizeOf<Win32WindowPlacement>();
    if (_getWindowPlacement(window, placement) == 0) return null;
    final rect = arena<Win32Rect>();
    if (placement.ref.isPlain) {
      // One that the viewer has snapped to half of the screen is plain too, and
      // [Win32WindowPlacement.normal] is where it was before that.
      return _getWindowRect(window, rect) == 0 ? null : rect.ref.frame;
    }
    rect.ref = placement.ref.normal;
    final monitor = _monitorFromRect(rect, 2 /* MONITOR_DEFAULTTONEAREST */);
    return placement.ref.frameOn(_infoOf(monitor, arena));
  });

  @override
  bool isCloaked(int window) => using((arena) {
    final by = arena<Uint32>(); // Windows itself cloaks, too: other desktops.
    const attribute = 14; // DWMWA_CLOAKED
    return _getWindowAttribute(window, attribute, by, 4) == 0 &&
        by.value & 1 /* DWM_CLOAKED_APP */ != 0;
  });

  @override
  void hide(int window) => _showWindowAsync(window, 0 /* SW_HIDE */);

  @override
  void place(int window, WindowFrame frame) => _setWindowPos(
    window,
    0,
    frame.x,
    frame.y,
    frame.width,
    frame.height,
    // SWP_ASYNCWINDOWPOS, SWP_NOOWNERZORDER, SWP_NOACTIVATE, SWP_NOZORDER.
    0x4000 | 0x200 | 0x10 | 0x4,
  );

  @override
  void focus(int window) => _setForegroundWindow(window);

  @override
  void setIcon(int window, int resource) {
    final dpi = _getDpiForWindow(window);
    if (dpi == 0) return; // It has gone.
    // The small one for the title bar, the big one for the taskbar: ICON_SMALL
    // with SM_CXSMICON and SM_CYSMICON, ICON_BIG with SM_CXICON and SM_CYICON.
    for (final (kind, widthMetric, heightMetric) in const [
      (0, 49, 50),
      (1, 11, 12),
    ]) {
      final width = _getSystemMetrics(widthMetric, dpi);
      final height = _getSystemMetrics(heightMetric, dpi);
      final icon = _icons[(resource, width, height)] ??= _loadImage(
        _getModuleHandle(0),
        resource,
        1 /* IMAGE_ICON */,
        width,
        height,
        0,
      );
      if (icon != 0) {
        _sendNotifyMessage(window, 0x80 /* WM_SETICON */, kind, icon);
      }
    }
  }

  @override
  void setEdge(int window, int rgb) {
    if (!isWindows11) return;
    using((arena) {
      // A COLORREF has blue first.
      final color = arena<Uint32>()
        ..value = (rgb & 0xFF) << 16 | rgb & 0xFF00 | rgb >> 16 & 0xFF;
      _setWindowAttribute(window, 34 /* DWMWA_BORDER_COLOR */, color, 4);
    });
  }
}

typedef _OnMonitor = Int32 Function(IntPtr, IntPtr, Pointer<Win32Rect>, IntPtr);

/// `RECT`.
final class Win32Rect extends Struct {
  @Int32()
  external int left;

  @Int32()
  external int top;

  @Int32()
  external int right;

  @Int32()
  external int bottom;

  WindowFrame get frame =>
      WindowFrame(x: left, y: top, width: right - left, height: bottom - top);
}

/// `WINDOWPLACEMENT`.
final class Win32WindowPlacement extends Struct {
  /// The size of this struct, which Windows wants to see first.
  @Uint32()
  external int size;

  @Uint32()
  external int flags;

  /// How the window is shown now.
  @Uint32()
  external int command;

  /// Its corner when it is minimised, and when it is maximised.
  @Array(4)
  external Array<Int32> corners;

  /// Where it goes back to from that.
  external Win32Rect normal;

  /// Whether it is neither minimised nor maximised: `SW_SHOWMINIMIZED`,
  /// `SW_SHOWMAXIMIZED`.
  bool get isPlain => command != 2 && command != 3;

  /// [normal] on the desktop. Windows counts it as if the work area of its
  /// [monitor] began where the monitor does.
  WindowFrame frameOn(Win32MonitorInfo monitor) {
    final WindowFrame(:x, :y, :width, :height) = normal.frame;
    return WindowFrame(
      x: x + monitor.workArea.left - monitor.area.left,
      y: y + monitor.workArea.top - monitor.area.top,
      width: width,
      height: height,
    );
  }
}

/// `MONITORINFO`.
final class Win32MonitorInfo extends Struct {
  /// The size of this struct, which Windows wants to see first.
  @Uint32()
  external int size;

  external Win32Rect area;

  external Win32Rect workArea;

  @Uint32()
  external int flags;
}
