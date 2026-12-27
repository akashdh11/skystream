import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_mpv_example/words.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'endurance.dart' show countOpenFiles;
import 'trial.dart';

/// Whether mpv's window is one of X11's.
final _isX11 =
    Platform.isLinux && (Platform.environment['WAYLAND_DISPLAY'] ?? '').isEmpty;

typedef _Heard = ({Duration at, EngineWindowEvent event});

/// [heard] without what mpv takes back by itself on X11, there and back within a
/// second. It takes a report of the desktop's that is older than its own request
/// for the viewer's doing (x11_common.c, `vo_x11_check_net_wm_state_change`).
/// That happens once for a change at most. More often, or for longer, and a
/// viewer would see it.
List<EngineWindowEvent> _withoutFlips(List<_Heard> heard) {
  bool isOpposite(_Heard one, _Heard other) =>
      one.event.runtimeType == other.event.runtimeType &&
      one.event != other.event;
  final left = <EngineWindowEvent>[];
  for (var i = 0; i < heard.length; i++) {
    left.add(heard[i].event);
    if (i + 2 < heard.length &&
        isOpposite(heard[i], heard[i + 1]) &&
        heard[i + 2].event == heard[i].event &&
        heard[i + 2].at - heard[i + 1].at < const Duration(seconds: 1)) {
      i += 2;
    }
  }
  return left;
}

/// W01 to W09 of the engine's plan (NP-04, Task 23): the player's own window.
final windows = [
  Check(
    'W01 it comes up with the film, at the place given',
    needsScreen: _none,
    (it) async {
      final window = it.player.window!;
      await window.place(frame: _frame, title: 'A film in its window');
      expect(window.isVisible, isFalse);
      await it.open(_mp4, start: 60);
      final took = await it.untilAt(60);
      expect(window.isVisible, isTrue, reason: '$it');
      final size = await _settled(it);
      if (Platform.isLinux) {
        // Whether it really goes the way the round was asked for.
        expect(
          await it.ask('current-gpu-context'),
          startsWith(_isX11 ? 'x11' : 'wayland'),
        );
      }
      // Linux doesn't say where a window is.
      final frame = await window.frame();
      if (Platform.isWindows) expect(frame, _frame);
      // Without the keyboard no key comes to the player.
      expect(await it.ask('focused'), isTrue);
      await it.playsOn(3);
      await _standsStill(it);
      expect(it.events.whereType<Failed>(), isEmpty, reason: '$it');
      return {
        'picture': took,
        'width': size.width,
        'height': size.height,
        if (frame != null) ...{'x': frame.x, 'y': frame.y},
      };
    },
  ),
  Check(
    'W02 it fills the screen and comes back as it was',
    needsScreen: _none,
    (it) async {
      final window = it.player.window!;
      final heard = <_Heard>[];
      final clock = Stopwatch()..start();
      window.events.listen(
        (event) => heard.add((at: clock.elapsed, event: event)),
      );
      await window.place(frame: _frame);
      await it.open(_mp4, start: 60);
      await it.untilAt(60);
      await _settled(it);
      final before = await window.frame();

      await window.setFullscreen(true);
      await it.until('it fills the screen', () => window.isFullscreen);
      await it.playsOn();
      await _standsStill(it);
      final full = it.player.osd!.size.value;
      expect(full.width, greaterThan(_size.width));
      await window.setFullscreen(false);
      await it.until('it is a window again', () => !window.isFullscreen);
      await _settled(it);
      expect(await window.frame(), before);

      await window.setMaximized(true);
      await it.until('it is maximized', () => window.isMaximized);
      await it.playsOn();
      await _standsStill(it);
      await window.setMaximized(false);
      await it.until('it is no longer maximized', () => !window.isMaximized);
      await _settled(it);
      expect(await window.frame(), before);

      final said = [
        for (final (:at, :event) in heard)
          '${describeWindowEvent(event)} at ${at.inMilliseconds} ms',
      ].join(', ');
      expect(
        _isX11 ? _withoutFlips(heard) : [for (final it in heard) it.event],
        const [
          WindowFullscreenChanged(true),
          WindowFullscreenChanged(false),
          WindowMaximizedChanged(true),
          WindowMaximizedChanged(false),
        ],
        reason: said,
      );
      // ignore: avoid_print
      if (heard.length > 4) print('W02 heard $said');
      return {
        'width': full.width,
        'height': full.height,
        if (_isX11) 'flips': (heard.length - 4) / 2,
      };
    },
  ),
  Check('W03 a drawing, a key and a click', needsScreen: _none, (it) async {
    await it.player.window!.place(frame: _frame);
    await it.open(_mp4, start: 60, autoPlay: false);
    await it.untilAt(60);
    final size = await _settled(it);
    final heard = <OsdEvent>[];
    final surface = OsdSurface(
      it.player.osd!,
      await OsdTextMeasurer.load(),
      onEvent: heard.add,
    );
    addTearDown(surface.dispose);
    final before = await Shot.of(it, 'window');
    const pink = Color(0xffff40a0);
    // A fifth of the window's width and height, in its middle.
    final button = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width / 5,
      height: size.height / 5,
    );
    surface.show(1, OsdScene([OsdBox(button, id: 'button', fill: pink)]));
    late Shot after;
    final clock = Stopwatch()..start();
    do {
      if (clock.elapsed.inSeconds > 5) fail('Nothing is drawn.');
      after = await Shot.of(it, 'window');
    } while (after.around(0.5, 0.5).to((r: 0xff, g: 0x40, b: 0xa0)) > 12);
    final drawn = clock.elapsedMilliseconds;
    final where = after.from(before)!;
    expect(where.x, closeTo(0.5, 0.01));
    expect(where.y, closeTo(0.5, 0.01));
    expect(where.share, closeTo(0.04, 0.004));

    await it.mpv.command(['keypress', MpvKeys.shortSeekForward]);
    await it.until(
      'the key arrives',
      () => heard.whereType<OsdKeyEvent>().any(
        (it) => it.key.name == MpvKeys.shortSeekForward,
      ),
      atMost: 5,
    );
    final Offset(:dx, :dy) = button.center;
    await it.mpv.command(['mouse', dx.round(), dy.round(), 0, 'single']);
    await it.until(
      'the click arrives',
      () => heard.whereType<OsdClick>().any((it) => it.id == 'button'),
      atMost: 5,
    );
    // The app does what they mean, not mpv.
    expect(it.now.paused, isTrue);
    expect(it.position, closeTo(60, 0.1));
    return {'width': size.width, 'ms': drawn};
  }),
  Check('W04 the close button only asks', needsScreen: _none, (it) async {
    final window = it.player.window!;
    // Without a place X11 may maximize it, and tell so.
    await window.place(frame: _frame);
    final heard = <EngineWindowEvent>[];
    window.events.listen(heard.add);
    await it.open(_mp4, start: 60);
    await it.untilAt(60);
    // This is what mpv makes of the button.
    await it.mpv.command(['keypress', 'CLOSE_WIN']);
    await it.until('it asks', () => heard.isNotEmpty, atMost: 5);
    await it.playsOn(2);
    expect(heard, const [WindowCloseRequested()]);
    expect(window.isVisible, isTrue);
    return const {};
  }),
  Check('W05 mpv goes away by itself', (it) async {
    final window = it.player.window;
    final heard = <EngineWindowEvent>[];
    window?.events.listen(heard.add);
    await window?.place(frame: _frame);
    await it.open(_mp4, start: 60);
    await it.untilAt(60);
    final before = it.mpv;
    before.command(['quit']).ignore();
    await it.until('the film fails', () => it.failures.isNotEmpty);
    expect(it.failures.single.recoverable, isFalse);
    expect(it.now.state, PlaybackState.failed);
    await it.open(_hls, start: 100);
    final took = await it.untilAt(100);
    await it.playsOn();
    expect(it.mpv, isNot(same(before)));
    expect(it.failures, hasLength(1));
    expect(window?.isVisible, isNot(isFalse));
    if (window != null) expect(heard, const [WindowLost()]);
    return {'next': took};
  }),
  Check('W06 ten players leave nothing behind', minutes: 4, (it) async {
    final threads = <int>[];
    final files = <int>[];
    var longest = Duration.zero;
    for (var i = 0; i < 10; i++) {
      final next = Trial(it.newPlayer);
      try {
        await next.open(_mp4, start: 60);
        await next.untilAt(60);
        final handle = await next.ask('window-id') as int?;
        final clock = Stopwatch()..start();
        await next.end();
        if (clock.elapsed > longest) longest = clock.elapsed;
        expect(next.mpv.isAlive, isFalse);
        if (Platform.isWindows) expect(_isWindow(handle!), 0);
      } finally {
        await next.end();
      }
      threads.add(await _countThreads());
      // On Linux each window has a line of its own to the desktop.
      if (Platform.isLinux) {
        files.add(await countOpenFiles());
      }
    }
    // What the first ones start for the whole process stays, and threads of its
    // own come and go. One that a player left behind would never go.
    final clock = Stopwatch()..start();
    while (threads.last > threads[2] && clock.elapsed.inSeconds < 20) {
      await waitFor(500);
      threads.add(await _countThreads());
    }
    expect(threads.last, lessThan(threads[2] + 3), reason: '$threads');
    if (files.isNotEmpty) {
      expect(files.last, lessThan(files[2] + 3), reason: '$files');
    }
    return {
      'threads': threads.last,
      if (files.isNotEmpty) 'files': files.last,
      'end': longest.inMilliseconds / 1000,
    };
  }),
  Check('W07 it stays for the next film, and hides', needsScreen: _none, (
    it,
  ) async {
    final window = it.player.window!;
    final size = it.player.osd!.size;
    await window.place(frame: _frame);
    await it.open(_mp4, start: 60);
    await it.untilAt(60);
    final before = await _settled(it);
    final blinks = <String>[];
    void look() {
      if (size.value != before) blinks.add('The size is ${size.value}.');
    }

    size.addListener(look);
    await it.open(_hls, start: 100);
    final took = await it.until('the next film shows', () {
      if (!window.isVisible) blinks.add('It is not there.');
      return it.now.state == PlaybackState.ready;
    });
    size.removeListener(look);
    expect(blinks, isEmpty);
    await it.playsOn();
    await window.hide();
    expect(window.isVisible, isFalse);
    expect(it.now.state, PlaybackState.idle);
    await it.open(_mp4, start: 30);
    await it.untilAt(30);
    expect(window.isVisible, isTrue);
    return {'next': took};
  }),
  // Wayland and Windows tell the place with the pointer's first event, whatever
  // the libmpv. On X11 ours does (mpv-x11-enter.patch).
  if (_isX11)
    Check(
      'W08 it comes up under a pointer that rests, and knows where that is',
      needsScreen: _none,
      (it) async {
        // Over the whole screen, so it is under the pointer wherever that is.
        await it.player.window!.place(frame: _frame, fullscreen: true);
        await it.open(_mp4, start: 60);
        await it.untilAt(60);
        await it.until(
          'it fills the screen',
          () => it.player.window!.isFullscreen,
        );
        late Map<Object?, Object?> told;
        final clock = Stopwatch()..start();
        do {
          if (clock.elapsed.inSeconds > 5) fail('No pointer came in: $told');
          await waitFor(50);
          told = (await it.ask('mouse-pos'))! as Map<Object?, Object?>;
        } while (told['hover'] != true);
        final (x, y) = _pointer();
        expect(told['x'], closeTo(x, 1), reason: '$told');
        expect(told['y'], closeTo(y, 1), reason: '$told');
        return {'x': x, 'y': y};
      },
    ),
  Check('W09 the picture leaves a side of it free', needsScreen: _none, (
    it,
  ) async {
    final Trial(:player) = it;
    await player.window!.place(frame: _frame);
    await it.open(_mp4, start: 60, autoPlay: false);
    await it.untilAt(60);
    final size = await _settled(it);

    /// Waits until the window has these colours, each at its place.
    Future<int> shows(String what, Map<(double, double), Rgb> colours) async {
      final clock = Stopwatch()..start();
      while (true) {
        final shot = await Shot.of(it, 'window');
        final off = {
          for (final MapEntry(key: (x, y), :value) in colours.entries)
            if (shot.around(x, y) case final seen when seen.to(value) > 40)
              (x, y): seen,
        };
        if (off.isEmpty) return clock.elapsedMilliseconds;
        if (clock.elapsed.inSeconds > 5) fail('$what: $off');
      }
    }

    // Its left edge is red, and its right one cyan. In 60 of 100 parts of the
    // width it is 60 parts high, too.
    const red = (r: 255, g: 0, b: 0);
    const cyan = (r: 0, g: 255, b: 255);
    const black = (r: 0, g: 0, b: 0);
    final whole = {(0.05, 0.9): red, (0.95, 0.9): cyan};
    await shows('all of the window', whole);
    await player.osd!.setPictureInsets(rightFraction: 0.4);
    final beside = {
      ...{(0.03, 0.7): red, (0.57, 0.7): cyan, (0.65, 0.7): black},
      ...{(0.03, 0.1): black, (0.57, 0.9): black},
    };
    final took = await shows('beside the right side', beside);
    await player.setVideoFit(VideoFit.crop);
    // The outer columns lie beyond its room then.
    await shows('cropped', {
      ...{(0.65, 0.5): black, (0.03, 0.9): (r: 0, g: 255, b: 0)},
      (0.57, 0.95): (r: 255, g: 0, b: 255),
    });
    await player.setVideoFit(VideoFit.stretch);
    await shows('stretched', {
      ...{(0.03, 0.9): red, (0.57, 0.9): cyan, (0.65, 0.5): black},
    });
    await player.setVideoFit(VideoFit.fit);
    await shows('as it is', beside);
    // The controls have all of the window still.
    expect(player.osd!.size.value, size);

    await it.open(_mp4, start: 30, autoPlay: false);
    await it.untilAt(30);
    await shows('the next film', beside);
    await player.osd!.setPictureInsets(leftFraction: 0.4);
    await shows('beside the left side', {
      ...{(0.35, 0.7): black, (0.43, 0.7): red, (0.97, 0.7): cyan},
    });
    await player.osd!.setPictureInsets();
    await shows('all of the window again', whole);
    return {'ms': took};
  }),
];

const _none = 'there is no window';

const _mp4 = 'prog.mp4';
const _hls = 'hls/master.m3u8';
// It fits beside the dock of a screen of 1024 x 768, or X11 makes it smaller.
const _frame = WindowFrame(x: 120, y: 90, width: 800, height: 450);
const _size = Size(800, 450);

/// Waits until the window is at [_frame], and answers the size of what is drawn
/// on. Linux doesn't say where a window is, so there that size has to do. On
/// Windows it is smaller: the frame holds the title bar and the borders too.
Future<Size> _settled(Trial it) async {
  final Trial(player: PlayerEngine(:osd, :window)) = it;
  final clock = Stopwatch()..start();
  while (true) {
    final frame = await window!.frame();
    final size = osd!.size.value;
    if (frame == null ? size == _size : frame == _frame) return size;
    if (clock.elapsed.inSeconds >= 5) {
      fail('Still not at $_frame after 5 s, but at $frame, $size.');
    }
    await waitFor(50);
  }
}

/// Pauses for as long as it takes to have a picture of the machine taken: while
/// a film plays, that one is torn or black.
Future<void> _standsStill(Trial it) async {
  await it.player.pause();
  await it.until('it pauses', () => it.now.paused);
  await waitFor(4000);
  await it.player.play();
  await it.playsOn();
}

/// How many threads this process has.
Future<int> _countThreads() async {
  if (Platform.isLinux) return Directory('/proc/self/task').listSync().length;
  if (Platform.isWindows) return _countThreadsOnWindows();
  final counted = await Process.run('sh', [
    '-c',
    'ps -M $pid | tail -n +2 | wc -l',
  ]);
  return int.parse((counted.stdout as String).trim());
}

/// Asked of Windows itself: to start PowerShell for it takes many seconds on a
/// busy machine.
int _countThreadsOnWindows() {
  // The threads of all processes, as they are now (TH32CS_SNAPTHREAD).
  final all = _createToolhelp32Snapshot(4, 0);
  expect(all, isNot(-1));
  try {
    // A THREADENTRY32: seven numbers, of which the first is its size in bytes and
    // the fourth the process.
    final entry = Uint32List(7)..[0] = 28;
    var count = 0;
    for (
      var isThere = _thread32First(all, entry.address);
      isThere != 0;
      isThere = _thread32Next(all, entry.address)
    ) {
      if (entry[3] == pid) count++;
    }
    return count;
  } finally {
    _closeHandle(all);
  }
}

@Native<IntPtr Function(Uint32, Uint32)>(symbol: 'CreateToolhelp32Snapshot')
external int _createToolhelp32Snapshot(int flags, int process);

@Native<Int32 Function(IntPtr, Pointer<Uint32>)>(
  symbol: 'Thread32First',
  isLeaf: true,
)
external int _thread32First(int snapshot, Pointer<Uint32> entry);

@Native<Int32 Function(IntPtr, Pointer<Uint32>)>(
  symbol: 'Thread32Next',
  isLeaf: true,
)
external int _thread32Next(int snapshot, Pointer<Uint32> entry);

@Native<Int32 Function(IntPtr)>(symbol: 'CloseHandle')
external int _closeHandle(int handle);

/// Whether Windows knows a window by this handle: not zero if it does.
final _isWindow = DynamicLibrary.open('user32.dll')
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindow');

/// Where the pointer is on the screen, as X11 itself says.
(int, int) _pointer() {
  final x11 = DynamicLibrary.open('libX11.so.6');
  final display = x11
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>)
      >('XOpenDisplay')(nullptr);
  if (display == nullptr) fail('X11 does not answer.');
  final root = x11
      .lookupFunction<
        UnsignedLong Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('XDefaultRootWindow')(display);
  // Two windows, two places and the buttons.
  final told = DynamicLibrary.process()
      .lookupFunction<
        Pointer<UnsignedLong> Function(UnsignedLong, UnsignedLong),
        Pointer<UnsignedLong> Function(int, int)
      >('calloc')(7, 8);
  try {
    final where = (told + 2).cast<Int>();
    x11.lookupFunction<
      Int Function(
        Pointer<Void>,
        UnsignedLong,
        Pointer<UnsignedLong>,
        Pointer<UnsignedLong>,
        Pointer<Int>,
        Pointer<Int>,
        Pointer<Int>,
        Pointer<Int>,
        Pointer<UnsignedInt>,
      ),
      int Function(
        Pointer<Void>,
        int,
        Pointer<UnsignedLong>,
        Pointer<UnsignedLong>,
        Pointer<Int>,
        Pointer<Int>,
        Pointer<Int>,
        Pointer<Int>,
        Pointer<UnsignedInt>,
      )
    >('XQueryPointer')(
      display,
      root,
      told,
      told + 1,
      where,
      where + 1,
      where + 2,
      where + 3,
      (where + 4).cast(),
    );
    return (where[0], where[1]);
  } finally {
    DynamicLibrary.process().lookupFunction<
      Void Function(Pointer<UnsignedLong>),
      void Function(Pointer<UnsignedLong>)
    >('free')(told);
    x11.lookupFunction<
      Int Function(Pointer<Void>),
      int Function(Pointer<Void>)
    >('XCloseDisplay')(display);
  }
}
