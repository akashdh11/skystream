import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';

void main() {
  ScreenSizes sizes(
    List<HostScreen> screens, {
    MpvPlatform platform = MpvPlatform.linux,
    bool isWayland = true,
  }) => ScreenSizes(
    MpvHostInfo(
      platform: platform,
      programFolder: '/',
      environment: {if (isWayland) 'WAYLAND_DISPLAY': 'wayland-0'},
      screens: () => screens,
    ),
  );

  test('on Windows and on X11 the numbers are right', () {
    const at150 = [(size: Size(2560, 1440), scale: 1.5)];
    final windows = sizes(at150, platform: MpvPlatform.windows);
    expect(windows.all, const [Size(2560, 1440)]);
    const twice = [(size: Size(1920, 1080), scale: 2.0)];
    expect(sizes(twice, isWayland: false).all, const [Size(3840, 2160)]);
  });

  test('on Wayland the lines are what a quarter of a scale leads to', () {
    for (final (height, scale, lines) in [
      (1080, 1, 1080),
      (1440, 1, 1440),
      (864, 2, 1080), // 125 %
      (617, 2, 1080), // 175 %
      (540, 2, 1080), // 200 %
      (1152, 2, 1440), // 125 %
      (960, 2, 1440), // 150 %
      (1728, 2, 2160), // 125 %
      (1440, 2, 2160), // 150 %
      (1234, 2, 2160), // 175 %
      (1080, 2, 2160), // 200 %
      (864, 3, 2160), // 250 %
      (720, 3, 2160), // 300 %
      // 1080 lines at 150 %, or 1440 at 200 %: rather the fewer.
      (720, 2, 1080),
      // 1600 lines at 150 %, which is no usual height here.
      (1067, 2, 1440),
    ]) {
      final screen = (
        size: Size((height * 16 / 9).roundToDouble(), height.toDouble()),
        scale: scale.toDouble(),
      );
      final [size] = sizes([screen]).all;
      expect(size.height, closeTo(lines, 3), reason: '$height at $scale');
      expect(size.width / size.height, closeTo(16 / 9, 0.01));
    }
  });

  test('a laptop of 16:10 has other lines', () {
    for (final (size, scale, pixels) in const [
      (Size(1536, 960), 2.0, Size(1920, 1200)), // 125 %
      (Size(1280, 800), 2.0, Size(1920, 1200)), // 150 %
      (Size(2048, 1280), 2.0, Size(2560, 1600)), // 125 %
      (Size(1707, 1067), 2.0, Size(2560, 1600)), // 150 %
      (Size(1440, 900), 2.0, Size(2880, 1800)), // 200 %
    ]) {
      final [guess] = sizes([(size: size, scale: scale)]).all;
      expect(guess.width, closeTo(pixels.width, 3), reason: '$size');
      expect(guess.height, closeTo(pixels.height, 3), reason: '$size');
    }
  });

  test('mpv knows better, and stays right when its window has gone', () {
    final it = sizes([(size: const Size(1280, 720), scale: 2)]);
    expect(it.all, const [Size(1920, 1080)]);
    it.hear('display-width', 2560);
    expect(it.all, const [Size(1920, 1080)]);
    it.hear('display-height', 1440);
    expect(it.all, const [Size(2560, 1440)]);
    it
      ..hear('display-width', null)
      ..hear('display-height', null);
    expect(it.all, const [Size(2560, 1440)]);
  });

  test('it says nothing of another screen that is there by now', () {
    var screens = const [(size: Size(1280, 720), scale: 2.0)];
    final it = ScreenSizes(
      MpvHostInfo(
        platform: MpvPlatform.linux,
        programFolder: '/',
        environment: const {'WAYLAND_DISPLAY': 'wayland-0'},
        screens: () => screens,
      ),
    );
    it
      ..hear('display-width', 2560)
      ..hear('display-height', 1440);
    expect(it.all, const [Size(2560, 1440)]);
    screens = const [(size: Size(3840, 2160), scale: 1)];
    expect(it.all, const [Size(3840, 2160)]);
    // It hears all that mpv tells.
    it.hear('volume', 80);
    expect(it.all, const [Size(3840, 2160)]);
    // The first one is back.
    screens = const [(size: Size(1280, 720), scale: 2)];
    expect(it.all, const [Size(2560, 1440)]);
  });

  test('but of two screens nobody knows which one it means', () {
    final it =
        sizes([
            (size: const Size(1280, 720), scale: 2),
            (size: const Size(3840, 2160), scale: 1),
          ])
          ..hear('display-width', 5760)
          ..hear('display-height', 1440);
    expect(it.all, const [Size(1920, 1080), Size(3840, 2160)]);
  });

  test('a round can make one up, whatever mpv says of its own', () {
    final before = SkyPlayerMpv.config;
    final end = withScreen(const Size(3840, 2160));
    final it = ScreenSizes(SkyPlayerMpv.config.host!)
      ..hear('display-width', 1024)
      ..hear('display-height', 768);
    expect(it.all, everyElement(const Size(3840, 2160)));
    expect(it.all, isNotEmpty);
    end();
    expect(SkyPlayerMpv.config, same(before));
  });

  test('a screen without a size is none', () {
    expect(sizes([(size: Size.zero, scale: 1)]).all, isEmpty);
    expect(sizes([]).all, isEmpty);
  });
}
