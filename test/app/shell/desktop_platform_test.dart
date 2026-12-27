// Which platforms the shell calls a desktop: the one set that F11 and the
// mouse's back button both ask (A2 of the final wave).
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/shell/desktop_platform.dart';

void main() {
  test('Windows, Linux and macOS are desktops, and no other platform is', () {
    const expected = {
      TargetPlatform.windows: true,
      TargetPlatform.linux: true,
      TargetPlatform.macOS: true,
      TargetPlatform.android: false,
      TargetPlatform.iOS: false,
      TargetPlatform.fuchsia: false,
    };
    expect(
      expected.keys,
      unorderedEquals(TargetPlatform.values),
      reason: 'a new platform is placed here too',
    );
    for (final platform in TargetPlatform.values) {
      expect(
        isDesktopPlatform(platform),
        expected[platform],
        reason: '$platform',
      );
    }
  });

  group('The line round the window', () {
    tearDown(() => debugWindowsBuild = null);

    test('is ours on Linux and on Windows before 11', () {
      for (final (build, isOurs) in [(19045, true), (22000, false)]) {
        debugWindowsBuild = build;
        for (final platform in TargetPlatform.values) {
          expect(
            drawsWindowEdge(platform),
            platform == TargetPlatform.linux ||
                (platform == TargetPlatform.windows && isOurs),
            reason: '$platform, $build',
          );
        }
      }
    });

    test(
      'goes by the build that Windows names, and is the system\'s where that '
      "can't be read",
      () {
        for (final (version, build) in [
          ('"Windows 10 Pro" 10.0 (Build 19045)', 19045),
          ('"Windows 11 Home" 10.0 (Build 26100)', 26100),
          ('something else', 22000),
        ]) {
          expect(windowsBuildIn(version), build);
        }
      },
    );
  });

  // Plan 1G's final wave, W3's D4: Wayland lets no client keep its window on
  // top.
  group('Stay on Top', () {
    tearDown(() => debugWaylandSession = null);

    test('works on every platform but Linux in a Wayland session', () {
      for (final wayland in [false, true]) {
        debugWaylandSession = wayland;
        for (final platform in TargetPlatform.values) {
          expect(
            staysOnTopWorks(platform),
            !(wayland && platform == TargetPlatform.linux),
            reason: '$platform, Wayland $wayland',
          );
        }
      }
    });

    test('a Wayland session has WAYLAND_DISPLAY set, and GDK_BACKEND does not '
        'put x11 first', () {
      const display = {'WAYLAND_DISPLAY': 'wayland-0'};
      expect(isWaylandEnvironment(display), isTrue);
      for (final backend in ['wayland', 'wayland,x11', '*', ' ']) {
        expect(
          isWaylandEnvironment({...display, 'GDK_BACKEND': backend}),
          isTrue,
          reason: backend,
        );
      }
      for (final backend in ['x11', 'x11,wayland', ' x11 , wayland']) {
        expect(
          isWaylandEnvironment({...display, 'GDK_BACKEND': backend}),
          isFalse,
          reason: backend,
        );
      }
      expect(isWaylandEnvironment(const {'DISPLAY': ':0'}), isFalse);
      expect(isWaylandEnvironment(const {'WAYLAND_DISPLAY': ''}), isFalse);
      expect(isWaylandEnvironment(const {}), isFalse);
    });
  });
}
