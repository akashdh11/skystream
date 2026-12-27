import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart' show MpvWithLog;
import 'package:skystream/app/desktop/desktop_engine.dart';
import 'package:skystream/app/desktop/foreground.dart' show foregroundChannel;

void main() {
  const untouched = MpvEngineConfig();
  setUp(() => SkyPlayerMpv.config = untouched);
  tearDown(() {
    SkyPlayerMpv.config = untouched;
    debugDefaultTargetPlatformOverride = null;
  });

  for (final system in [TargetPlatform.windows, TargetPlatform.linux]) {
    for (final channel in AppChannel.values) {
      test('on ${system.name} the ${channel.name} app\'s player has its id and '
          'name, before anything is waited for', () {
        debugDefaultTargetPlatformOverride = system;
        setUpDesktopEngine(
          channel: channel,
          temporary: () => Completer<Directory>().future,
        );
        expect(SkyPlayerMpv.config.appId, channel.applicationId);
        expect(SkyPlayerMpv.config.appName, channel.displayName);
        expect(SkyPlayerMpv.config.cacheDir, isNull);
        expect(SkyPlayerMpv.config.titleBar, MpvTitleBar.none);
      });
    }
  }

  test(
    'it keeps what helps the next film where "Clear cache" finds it',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      setUpDesktopEngine(
        channel: AppChannel.preview,
        temporary: () async => Directory('/cache/temp'),
      );
      await pumpEventQueue();
      expect(SkyPlayerMpv.config.cacheDir, p.join('/cache/temp', 'mpv'));
      expect(SkyPlayerMpv.config.appId, 'dev.akash.skystream.preview');
      expect(SkyPlayerMpv.config.appName, 'SkyStream Preview');
    },
  );

  test(
    "the film's window has the same line round it on Windows 11 as the app's "
    'own, which the runner asks for',
    () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      setUpDesktopEngine(temporary: () => Completer<Directory>().future);
      final edge = SkyPlayerMpv.config.windowsEdge!;
      final part = '0x${(edge & 0xFF).toRadixString(16).toUpperCase()}';
      expect(edge, (edge & 0xFF) * 0x010101, reason: 'a grey');
      expect(
        File('windows/runner/win32_window.cpp').readAsStringSync(),
        contains('RGB($part, $part, $part)'),
      );
    },
  );

  test('a folder that fails costs nothing else', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    setUpDesktopEngine(
      temporary: () async => throw const FileSystemException('full'),
    );
    await pumpEventQueue();
    expect(SkyPlayerMpv.config.appId, 'dev.akash.skystream');
    expect(SkyPlayerMpv.config.cacheDir, isNull);
  });

  // The device tests set an mpv of their own before the app starts.
  test('what a test has set before stays', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    MpvWithLog.keep();
    final before = SkyPlayerMpv.config;
    expect(before.clientFactory, isNotNull);
    setUpDesktopEngine(temporary: () async => Directory('/cache/temp'));
    expect(SkyPlayerMpv.config.clientFactory, same(before.clientFactory));
    await pumpEventQueue();
    expect(SkyPlayerMpv.config.clientFactory, same(before.clientFactory));
    expect(SkyPlayerMpv.config.cacheDir, isNotNull);
  });

  group('the media controls find the icon by the desktop file', () {
    late Directory entries;
    setUp(() => entries = Directory.systemTemp.createTempSync('entries_'));
    tearDown(() => entries.deleteSync(recursive: true));

    String? entryOn(
      TargetPlatform system,
      File file, {
      AppChannel channel = AppChannel.production,
    }) {
      debugDefaultTargetPlatformOverride = system;
      setUpDesktopEngine(
        channel: channel,
        temporary: () => Completer<Directory>().future,
        debEntry: file,
      );
      return SkyPlayerMpv.config.desktopEntry;
    }

    test('of the .deb where it is there', () {
      final file = File(p.join(entries.path, 'skystream.desktop'));
      expect(entryOn(TargetPlatform.linux, file), isNull);
      file.createSync();
      expect(entryOn(TargetPlatform.linux, file), 'skystream');
    });

    test('which is not a preview\'s, installed beside it', () {
      final file = File(p.join(entries.path, 'skystream.desktop'))
        ..createSync();
      expect(
        entryOn(TargetPlatform.linux, file, channel: AppChannel.preview),
        isNull,
      );
    });

    test('and Windows has none', () {
      final file = File(p.join(entries.path, 'skystream.desktop'))
        ..createSync();
      expect(entryOn(TargetPlatform.windows, file), isNull);
    });
  });

  test('a window of the player under X11 is given the app\'s icon', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(foregroundChannel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(foregroundChannel, null),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    setUpDesktopEngine(temporary: () => Completer<Directory>().future);
    SkyPlayerMpv.config.onX11Window!(42);
    await pumpEventQueue();
    expect(calls.single.method, 'icon');
    expect(calls.single.arguments, 42);
  });

  test('where another engine plays, nothing is asked or set', () {
    for (final system in TargetPlatform.values) {
      if (system == TargetPlatform.windows || system == TargetPlatform.linux) {
        continue;
      }
      debugDefaultTargetPlatformOverride = system;
      setUpDesktopEngine(temporary: () => throw StateError(system.name));
      expect(SkyPlayerMpv.config, same(untouched));
    }
  });

  // mpv's own window takes its icon from the program by this number.
  test('the number of the icon is the one in the Windows program', () {
    final header = File('windows/runner/resource.h').readAsStringSync();
    final number = RegExp(r'#define IDI_APP_ICON\s+(\d+)').firstMatch(header)!;
    expect(untouched.windowsIconResource, int.parse(number.group(1)!));
  });
}
