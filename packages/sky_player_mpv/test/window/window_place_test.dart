import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/win32_window.dart';
import 'package:sky_player_mpv/src/window/window_place.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// What `AdjustWindowRectExForDpi` says at a scale of 100 % and of 150 %.
const _at100 = (left: 8, top: 31, right: 8, bottom: 8);
const _at150 = (left: 11, top: 45, right: 11, bottom: 11);
const _at200 = (left: 13, top: 58, right: 13, bottom: 13);

WindowFrame _at(int x, int y, int width, int height) =>
    WindowFrame(x: x, y: y, width: width, height: height);

/// A full HD monitor with the taskbar of Windows 11 at the bottom.
final _main = Win32Monitor(
  area: _at(0, 0, 1920, 1080),
  workArea: _at(0, 0, 1920, 1032),
  borders: _at100,
);

/// A bigger one to its left, at 150 %.
final _left = Win32Monitor(
  area: _at(-2560, -200, 2560, 1440),
  workArea: _at(-2560, -200, 2560, 1368),
  borders: _at150,
);

/// The same with Windows 11, which draws a thicker line there.
final _left11 = Win32Monitor(
  area: _left.area,
  workArea: _left.workArea,
  borders: _at150,
  line: 2,
);

/// A laptop's, at 200 %.
final _fine = Win32Monitor(
  area: _at(0, 0, 3456, 1992),
  workArea: _at(0, 0, 3456, 1896),
  borders: _at200,
  line: 2,
);

Win32Monitor _withTaskbar({int left = 0, int top = 0}) => Win32Monitor(
  area: _at(0, 0, 1920, 1080),
  workArea: _at(left, top, 1920 - left, 1080 - top),
  borders: _at100,
);

void main() {
  group('on Windows', () {
    // What mpv is told, written out, and where its own arithmetic then puts the
    // window. The third is what the viewer sees: the visible part of the app's
    // window and that of mpv's.
    for (final (name, frame, monitors, border, screen, geometry)
        in <
          (String, WindowFrame, List<Win32Monitor>, WindowsBorder, int, String)
        >[
          (
            'Windows 11',
            _at(320, 156, 1280, 720),
            [_main],
            WindowsBorder.thin,
            0,
            '1264x711+327+156',
          ),
          (
            'Windows 10, where mpv\'s window has no invisible borders',
            _at(320, 156, 1280, 720),
            [_main],
            WindowsBorder.none,
            0,
            '1266x713+327+156',
          ),
          (
            'the system\'s title bar',
            _at(320, 156, 1280, 720),
            [_main],
            WindowsBorder.full,
            0,
            '1264x681+327+156',
          ),
          (
            'a second monitor to the left, at another scale',
            _at(-2000, 100, 1920, 1080),
            [_main, _left11],
            WindowsBorder.thin,
            1,
            '1898x1067+569+300',
          ),
          (
            'the same on Windows 10',
            _at(-2000, 100, 1920, 1080),
            [_main, _left],
            WindowsBorder.none,
            1,
            '1900x1070+570+300',
          ),
          (
            'a visible line of two pixels, at 200 %',
            _at(120, 120, 1600, 1000),
            [_fine],
            WindowsBorder.thin,
            0,
            '1574x985+131+120',
          ),
          (
            'and with the system\'s title bar',
            _at(120, 120, 1600, 1000),
            [_fine],
            WindowsBorder.full,
            0,
            '1574x929+131+120',
          ),
          (
            'the taskbar at the top',
            _at(320, 200, 1280, 720),
            [_withTaskbar(top: 48)],
            WindowsBorder.thin,
            0,
            '1264x711+327+152',
          ),
          (
            'the taskbar on the left',
            _at(320, 200, 1280, 720),
            [_withTaskbar(left: 62)],
            WindowsBorder.none,
            0,
            '1266x713+265+200',
          ),
          (
            'a window half off the left edge',
            _at(-600, 156, 1280, 720),
            [_main],
            WindowsBorder.thin,
            0,
            '1264x711+-593+156',
          ),
          (
            'a window that lies on two monitors, most of it on the left one',
            _at(-900, 0, 1280, 720),
            [_main, _left11],
            WindowsBorder.thin,
            1,
            '1258x707+1669+200',
          ),
          (
            'in the corner of the work area',
            _at(-7, 0, 974, 1039),
            [_main],
            WindowsBorder.thin,
            0,
            '958x1030+0+0',
          ),
        ]) {
      test('mpv\'s window covers the app\'s: $name', () {
        final place = placeOnWindows(
          frame,
          monitors: monitors,
          border: border,
          fillsScreen: false,
        )!;
        expect((place.screen, place.geometry), (screen, geometry));

        final outer = _mpvPuts(place, monitors, border);
        expect(outer, place.outer);
        final monitor = monitors[screen];
        expect(
          border == WindowsBorder.none ? outer : _seen(outer, monitor),
          _seen(frame, monitor),
        );
        // And the app's window comes back where it was.
        expect(
          frameOnWindows(outer, monitors: monitors, border: border),
          frame,
        );
      });
    }

    test('a window bigger than the screen is mpv\'s to shrink and ours to '
        'correct', () {
      final frame = _at(-100, -20, 2200, 1200);
      final place = placeOnWindows(
        frame,
        monitors: [_main],
        border: WindowsBorder.thin,
        fillsScreen: false,
      )!;
      expect(place.outer, frame);
      expect(_mpvPuts(place, [_main], WindowsBorder.thin), isNot(frame));
    });

    for (final (name, frame) in [
      ('a maximised window', _at(-8, -8, 1936, 1048)),
      ('a full screen', _at(0, 0, 1920, 1080)),
    ]) {
      test('$name goes back to one in the middle of its monitor', () {
        final place = placeOnWindows(
          frame,
          monitors: [_main],
          border: WindowsBorder.thin,
          fillsScreen: true,
        )!;
        expect(place.outer, _at(320, 172, 1280, 688));
        expect(_mpvPuts(place, [_main], WindowsBorder.thin), place.outer);
      });
    }

    test('one that goes full screen keeps the place it had before', () {
      final frame = _at(320, 156, 1280, 720);
      final place = placeOnWindows(
        frame,
        monitors: [_main],
        border: WindowsBorder.thin,
        fillsScreen: true,
      )!;
      expect(place.outer, frame);
    });

    test('a window as big as the screen that is neither keeps its size', () {
      final frame = _at(-7, 0, 1934, 1039);
      final place = placeOnWindows(
        frame,
        monitors: [_main],
        border: WindowsBorder.thin,
        fillsScreen: false,
      )!;
      expect(place.outer, frame);
      expect(_mpvPuts(place, [_main], WindowsBorder.thin), frame);
    });

    test('a minimised window has no place, nor a size worth keeping', () {
      expect(
        placeOnWindows(
          _at(-32000, -32000, 160, 28),
          monitors: [_main, _left],
          border: WindowsBorder.thin,
          fillsScreen: false,
        ),
        null,
      );
    });

    test('a frame that is on no monitor comes back as it is', () {
      final frame = _at(-2000, 100, 1280, 720);
      expect(
        frameOnWindows(frame, monitors: [_main], border: WindowsBorder.none),
        frame,
      );
    });
  });

  group('on X11', () {
    test('the content goes to the place, also left of the main screen', () {
      String place(WindowFrame frame) => placeOnX11(frame, isUp: false);
      expect(place(_at(320, 156, 1280, 720)), '1280x720+320+156');
      expect(place(_at(-1600, -20, 1280, 720)), '1280x720+-1600+-20');
      // mpv would count from the corner of a monitor that nobody here knows.
      expect(placeOnX11(_at(320, 156, 1280, 720), isUp: true), '1280x720');
    });
  });

  group('on Wayland', () {
    // The app knows whole scales only, and goes by the next one up: at 125 % its
    // frame counts four pixels where the screen has two and a half.
    for (final (scale, size) in [
      (1.0, '1280x720'),
      (1.25, '800x450'),
      (1.5, '960x540'),
      (2.0, '1280x720'),
      (2.25, '960x540'),
      (0.75, '960x540'),
    ]) {
      test('mpv\'s window is as big as the app\'s at a scale of $scale', () {
        final frame = _at(5, 6, 1280, 720);
        expect(sizeOnWayland(frame, scale), size);
        // And the other way round, for a window the viewer has resized.
        final [width, height] = [
          for (final side in size.split('x')) int.parse(side),
        ];
        expect(
          frameOnLinux(
            _at(5, 6, 1, 1),
            width: width,
            height: height,
            scale: scale,
          ),
          frame,
        );
      });
    }

    test('nor does it grow or shrink from one film to the next', () {
      for (var width = 900; width < 910; width++) {
        for (final scale in [1.0, 1.25, 1.5, 1.75, 1.3333]) {
          final frame = _at(0, 0, width, 600);
          final first = sizeOnWayland(frame, scale);
          final back = frameOnLinux(
            frame,
            width: int.parse(first.split('x').first),
            height: int.parse(first.split('x').last),
            scale: scale,
          );
          expect(sizeOnWayland(back, scale), first, reason: '$width, $scale');
        }
      }
    });
  });

  test('the middle of a second monitor is on that one', () {
    expect(middleOf(_at(1920, 30, 1920, 1080)), _at(2240, 210, 1280, 720));
  });
}

/// The part of a window on [monitor] that can be seen: Windows draws one line of
/// its frame, and leaves the rest of it invisible.
WindowFrame _seen(WindowFrame outer, Win32Monitor monitor) {
  final Win32Monitor(:borders, :line) = monitor;
  return _at(
    outer.x + borders.left - line,
    outer.y,
    outer.width - borders.left - borders.right + 2 * line,
    outer.height - borders.bottom + line,
  );
}

/// Where a new window of mpv's comes up, its frame included.
///
/// This is mpv 0.42's own arithmetic, written down from `window_resize`,
/// `add_window_borders` and `adjust_working_area_for_extended_frame`
/// (w32_common.c), `vo_calc_window_geometry` (win_state.c) and
/// `m_geometry_apply` (m_option.c). It runs twice, as there: mpv sees the
/// invisible borders only once the window shows.
WindowFrame _mpvPuts(
  WindowPlace place,
  List<Win32Monitor> monitors,
  WindowsBorder border,
) {
  WindowFrame pass(Win32Monitor monitor, {required bool isShown}) {
    final Win32Monitor(:workArea, borders: around, :line) = monitor;
    final drawn = switch (border) {
      WindowsBorder.full => around,
      WindowsBorder.thin => (
        left: around.left,
        top: line,
        right: around.right,
        bottom: around.bottom,
      ),
      WindowsBorder.none => (left: 0, top: 0, right: 0, bottom: 0),
    };
    final unseen = !isShown || border == WindowsBorder.none
        ? (left: 0, top: 0, right: 0, bottom: 0)
        : (
            left: around.left - line,
            top: 0,
            right: around.right - line,
            bottom: around.bottom - line,
          );
    final left = workArea.x + drawn.left - unseen.left;
    final top = workArea.y + drawn.top - unseen.top;
    final width =
        workArea.x + workArea.width - drawn.right + unseen.right - left;
    final height =
        workArea.y + workArea.height - drawn.bottom + unseen.bottom - top;

    final match = RegExp(r'^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)$')
        .firstMatch(place.geometry)!;
    var [w, h, x, y] = [for (var i = 1; i <= 4; i++) int.parse(match[i]!)];
    if (w > width || h > height) {
      final aspect = w / h;
      if (width / height <= aspect) {
        w = width;
        h = max(width ~/ aspect, 1);
      } else {
        w = max((height * aspect).toInt(), 1);
        h = height;
      }
    }
    return _at(
      left + x - drawn.left,
      top + y - drawn.top,
      w + drawn.left + drawn.right,
      h + drawn.top + drawn.bottom,
    );
  }

  final first = pass(monitors[place.screen], isShown: false);
  return pass(monitors[monitorOf(first, monitors)!], isShown: true);
}
