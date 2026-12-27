import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_method_channel.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelFlutterTorrentServer();
  final channel = platform.methodChannel;
  final log = <MethodCall>[];

  void handle(Future<Object?>? Function(MethodCall) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          log.add(call);
          return handler(call);
        });
  }

  tearDown(() {
    log.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('authToken is null before start', () {
    expect(platform.authToken, isNull);
  });

  test('start() takes the per-launch token from the native side', () async {
    handle((_) async => {'port': 8090, 'token': 'c' * 64});

    final port = await platform.start();

    expect(port, 8090);
    expect(
      platform.authToken,
      'c' * 64,
      reason:
          'without the token nothing in the app can list torrents or read '
          'settings; the server answers 401',
    );
  });

  test('stop() forgets the token', () async {
    handle(
      (call) async =>
          call.method == 'start' ? {'port': 8090, 'token': 'd' * 64} : null,
    );

    await platform.start();
    expect(platform.authToken, 'd' * 64);

    await platform.stop();
    expect(platform.authToken, isNull);
  });

  test('stop() forgets the token of a native stop that failed too', () async {
    // What Go throws is an error answer.
    handle((call) async {
      if (call.method == 'stop') throw PlatformException(code: 'STOP_ERROR');
      return {'port': 8090, 'token': 'e' * 64};
    });

    await platform.start();
    await expectLater(platform.stop(), throwsA(isA<PlatformException>()));
    expect(platform.authToken, isNull);
  });

  test('externalPlayer() tells the native side when its hold begins and '
      'when it ends', () async {
    handle((_) async => true);

    const words = (
      channel: 'Torrents',
      title: 'Playing',
      text: 'It goes on',
      stop: 'Stop',
    );
    expect(await platform.externalPlayer(holds: true, words: words), isTrue);
    expect(await platform.externalPlayer(holds: false), isTrue);

    expect(
      [for (final call in log) call.method],
      ['externalPlayer', 'externalPlayer'],
    );
    expect(log.first.arguments, {
      'holds': true,
      'channel': 'Torrents',
      'title': 'Playing',
      'text': 'It goes on',
      'stop': 'Stop',
    });
    expect(log.last.arguments, {'holds': false});
  });

  group('a hold for an external player', () {
    test('stands on iOS, which needs nothing and answers nothing', () async {
      handle((_) async => null);
      expect(await platform.externalPlayer(holds: true), isTrue);
    });

    test('is none when Android refuses', () async {
      handle((_) async => false);
      expect(await platform.externalPlayer(holds: true), isFalse);
    });

    test('is none when the native side fails', () async {
      handle((_) async => throw PlatformException(code: 'PLUGIN_ERROR'));
      expect(await platform.externalPlayer(holds: true), isFalse);
      // Nobody waits for the end of one, and it throws nothing either.
      expect(await platform.externalPlayer(holds: false), isFalse);
    });

    test('is none without an answer in five seconds', () async {
      expect(platform.externalPlayerLimit, const Duration(seconds: 5));
      final hurried = MethodChannelFlutterTorrentServer()
        ..externalPlayerLimit = const Duration(milliseconds: 20);
      final late = Completer<Object?>();
      handle((_) => late.future);
      expect(await hurried.externalPlayer(holds: true), isFalse);
      late.complete(true);
    });

    test('ends when the native side says so', () async {
      var ends = 0;
      final listening = platform.externalPlayerEnded.listen((_) => ends += 1);
      addTearDown(listening.cancel);

      Future<void> native(String method) => TestDefaultBinaryMessengerBinding
          .instance
          .defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            channel.codec.encodeMethodCall(MethodCall(method)),
            (_) {},
          );
      await native('externalPlayerEnded');
      await native('somethingElse');
      await pumpEventQueue();
      expect(ends, 1);
    });
  });

  test('a native side that returns no token leaves authToken null', () async {
    handle((_) async => {'port': 8090});

    expect(await platform.start(), 8090);
    expect(platform.authToken, isNull);
  });

  group('on Android and iOS', () {
    late ServerSocket listening;

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      FlutterTorrentServerPlatform.instance = platform;
      listening = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      listening.listen((socket) => socket.destroy());
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await listening.close();
    });

    test('start returns the native port, not 8090', () async {
      // The Go server takes 8090 when it is free and another port when it
      // isn't (another app's TorrServer); the plugins pass on the one it
      // returns. Pinned as source: no test here builds the Kotlin or Swift.
      final kotlin = File(
        'android/src/main/kotlin/com/example/flutter_torrent_server/'
        'FlutterTorrentServerPlugin.kt',
      ).readAsStringSync();
      final swift = File(
        'ios/Classes/FlutterTorrentServerPlugin.swift',
      ).readAsStringSync();
      expect(kotlin, contains('serverPort = TorrServer.startTorrentServer('));
      expect(swift, contains('TorrServerStartTorrentServer('));
      expect(kotlin, isNot(contains('8090')));
      expect(swift, isNot(contains('8090')));

      handle((_) async => {'port': listening.port, 'token': 'e' * 64});
      expect(await FlutterTorrentServer().start(), listening.port);
    });

    test('every block that calls TorrServer starts on a goThread', () {
      // Go's threads carry a film's bytes, and inherit the priority of the
      // thread that calls into Go: a plain thread's is below the player's
      // threads'. Pinned as source: no test here builds the Kotlin.
      final kotlin = File(
        'android/src/main/kotlin/com/example/flutter_torrent_server/'
        'FlutterTorrentServerPlugin.kt',
      ).readAsStringSync();
      // The text of each block opened by [opener], up to its closing brace.
      List<String> blocks(RegExp opener) => [
        for (final match in opener.allMatches(kotlin))
          () {
            var depth = 0;
            for (var i = match.end - 1; i < kotlin.length; i++) {
              if (kotlin[i] == '{') depth++;
              if (kotlin[i] == '}' && --depth == 0) {
                return kotlin.substring(match.start, i + 1);
              }
            }
            return kotlin.substring(match.start);
          }(),
      ];
      final plain = blocks(RegExp(r'(?<![A-Za-z])thread \{'));
      final go = blocks(RegExp(r'\bgoThread \{'));
      for (final block in plain) {
        expect(block, isNot(contains('TorrServer.')));
      }
      expect(
        go.where((b) => b.contains('TorrServer.startTorrentServer(')),
        hasLength(1),
      );
    });

    test('a stop ends a start that still looks for its server', () async {
      // Natively the stop comes after the start, so what the start looks for
      // is gone: the next start waits for it, and half a minute of looking
      // would hold up the next film.
      final port = listening.port;
      await listening.close();
      handle(
        (call) async =>
            call.method == 'start' ? {'port': port, 'token': 'f' * 64} : null,
      );
      final server = FlutterTorrentServer();
      final started = expectLater(server.start(), throwsA(isA<Exception>()));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await server.stop();
      await started.timeout(const Duration(seconds: 10));
    });

    test('start connects at once', () async {
      // The Go start returns once its socket listens: no wait before the
      // first look.
      handle((_) async => {'port': listening.port, 'token': 'f' * 64});
      final watch = Stopwatch()..start();
      await FlutterTorrentServer().start();
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 400)));
    });
  });
}
