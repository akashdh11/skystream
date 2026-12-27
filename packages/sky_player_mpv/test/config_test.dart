import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';

void main() {
  MpvHostInfo linux(Map<String, String> environment) => MpvHostInfo(
    platform: MpvPlatform.linux,
    programFolder: '/opt/app',
    environment: environment,
  );

  test('the config has safe defaults', () {
    const config = MpvEngineConfig();
    expect(config.appId, 'sky_player');
    expect(config.appName, 'Player');
    expect(config.desktopEntry, isNull);
    expect(config.libraryPath, isNull);
    expect(config.fontsDir, isNull);
    expect(config.logLevel, 'warn');
    expect(config.titleBar, MpvTitleBar.none);
    expect(config.cacheDir, isNull);
    expect(config.windowsIconResource, 101);
    expect(config.windowsEdge, isNull);
    expect(config.onX11Window, isNull);
    expect(config.clientFactory, isNull);
    expect(config.host, isNull);
    // An app that sets nothing gets these.
    expect(SkyPlayerMpv.config, same(config));
  });

  test('a changed config keeps all the rest', () {
    Future<MpvClient> start(Map<String, String> options) =>
        throw UnimplementedError();
    void iconFor(int window) {}
    final config = MpvEngineConfig(
      libraryPath: '/lib',
      fontsDir: '/fonts',
      logLevel: 'info',
      titleBar: MpvTitleBar.system,
      windowsIconResource: 7,
      host: linux(const {}),
      clientFactory: start,
    );
    final changed = config.copyWith(
      appId: 'org.example.player',
      appName: 'The Player',
      desktopEntry: 'player',
      cacheDir: '/cache',
      windowsEdge: 0x2E2E2E,
      onX11Window: iconFor,
    );
    expect(changed.appId, 'org.example.player');
    expect(changed.appName, 'The Player');
    expect(changed.desktopEntry, 'player');
    expect(changed.cacheDir, '/cache');
    for (final it in [changed, changed.copyWith()]) {
      expect(it.libraryPath, '/lib');
      expect(it.fontsDir, '/fonts');
      expect(it.logLevel, 'info');
      expect(it.titleBar, MpvTitleBar.system);
      expect(it.windowsIconResource, 7);
      expect(it.host, same(config.host));
      expect(it.clientFactory, same(start));
      expect(it.desktopEntry, 'player');
      expect(it.cacheDir, '/cache');
      expect(it.windowsEdge, 0x2E2E2E);
      expect(it.onX11Window, same(iconFor));
    }
  });

  test('host info knows a Wayland session from an X11 one', () {
    final wayland = linux({'WAYLAND_DISPLAY': 'wayland-0'});
    expect(wayland.isWaylandSession, isTrue);

    final x11 = linux({'DISPLAY': ':0'});
    expect(x11.isWaylandSession, isFalse);

    // Most Wayland desktops run an X server too, for older programs.
    final both = linux({'WAYLAND_DISPLAY': 'wayland-0', 'DISPLAY': ':0'});
    expect(both.isWaylandSession, isTrue);
  });

  test('host info takes an empty variable as none, a socket as Wayland', () {
    final empty = linux({'WAYLAND_DISPLAY': '', 'DISPLAY': ':0'});
    expect(empty.isWaylandSession, isFalse);
    expect(linux({'WAYLAND_SOCKET': '5'}).isWaylandSession, isTrue);
  });

  test('a made-up host has no files', () {
    final host = linux(const {});
    expect(host.fileExists(Platform.resolvedExecutable), isFalse);
  });

  test('the current host is this machine', () {
    final host = MpvHostInfo.current();
    expect(host.platform.name, Platform.operatingSystem);
    // One harmless variable: a failure prints what it compares.
    expect(host.environment['PATH'], Platform.environment['PATH']);
    final program = File(Platform.resolvedExecutable);
    expect(host.programFolder, program.parent.path);
    expect(host.fileExists(program.path), isTrue);
    expect(host.fileExists('${program.path}.missing'), isFalse);
  });
}
