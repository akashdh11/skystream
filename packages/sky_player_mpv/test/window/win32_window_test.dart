import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/win32_window.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

// The numbers are what a C compiler makes of windef.h and winuser.h for 64-bit
// Windows. Windows writes into this memory, so a field in the wrong place would
// put the window in the wrong place too.
void main() {
  test('struct sizes match winuser.h on 64-bit', () {
    expect(sizeOf<Win32Rect>(), 16);
    expect(sizeOf<Win32MonitorInfo>(), 40);
    expect(sizeOf<Win32WindowPlacement>(), 44);
  });

  test('every field lies where winuser.h has it', () {
    using((arena) {
      final memory = arena<Int32>(11);
      for (var i = 0; i < 11; i++) {
        memory[i] = i * i;
      }

      final info = memory.cast<Win32MonitorInfo>().ref;
      expect((info.size, info.flags), (0, 81));
      expect(
        (info.area.left, info.area.top, info.area.right, info.area.bottom),
        (1, 4, 9, 16),
      );
      expect(
        info.workArea.frame,
        const WindowFrame(x: 25, y: 36, width: 49 - 25, height: 64 - 36),
      );

      final placement = memory.cast<Win32WindowPlacement>().ref;
      expect((placement.size, placement.flags, placement.command), (0, 1, 4));
      expect((placement.corners[0], placement.corners[3]), (9, 36));
      expect(
        placement.normal.frame,
        const WindowFrame(x: 49, y: 64, width: 81 - 49, height: 100 - 64),
      );
    });
  });

  // winuser.h calls them workspace coordinates. Without this a window would creep
  // up under the taskbar, a little further each time.
  test('a taskbar on the left or at the top moves the place of a maximised '
      'window', () {
    using((arena) {
      final placement = arena<Win32WindowPlacement>().ref;
      placement.normal
        ..left = -1700
        ..top = 100
        ..right = -700
        ..bottom = 700;
      final monitor = arena<Win32MonitorInfo>().ref;
      monitor.area
        ..left = -1920
        ..top = -200;
      for (final (left, top, x, y) in [
        (-1920, -200, -1700, 100),
        (-1920, -152, -1700, 148),
        (-1858, -200, -1638, 100),
      ]) {
        monitor.workArea
          ..left = left
          ..top = top;
        expect(
          placement.frameOn(monitor),
          WindowFrame(x: x, y: y, width: 1000, height: 600),
        );
      }
    });
  });

  test('only a minimised or maximised window has another place', () {
    using((arena) {
      final placement = arena<Win32WindowPlacement>().ref;
      for (final (command, isPlain) in [(1, true), (2, false), (3, false)]) {
        placement.command = command;
        expect(placement.isPlain, isPlain);
      }
    });
  });
}
