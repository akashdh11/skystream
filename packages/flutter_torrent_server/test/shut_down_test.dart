import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_method_channel.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_platform_interface.dart';
import 'package:flutter_torrent_server/torrserver_binary.dart';
import 'package:flutter_torrent_server/torrserver_process.dart';
import 'package:path/path.dart' as p;

import 'fake_processes.dart';

/// Processes the system takes its time to start.
class _SlowProcesses extends FakeProcesses {
  Completer<void>? holdStart;

  @override
  Future<Process> start(
    String binary,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    await holdStart?.future;
    return super.start(binary, arguments, environment: environment);
  }
}

/// Factory Reset's end of TorrServer, which it deletes the files of next.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('on the desktops', () {
    late Directory support;
    late _SlowProcesses processes;
    late TorrServerBinary binary;
    late FlutterTorrentServerDesktop desktop;

    setUp(() {
      support = Directory.systemTemp.createTempSync('torrserver shutdown');
      processes = _SlowProcesses();
      binary = TorrServerBinary(
        processes: processes,
        supportDirectory: () async => support,
        loadAsset: (_) async => ByteData(8),
      );
      desktop = FlutterTorrentServerDesktop(process: TorrServerProcess(binary));
    });

    tearDown(() => support.deleteSync(recursive: true));

    /// A shutdown that has to be over in real time, though something hangs.
    void hurry() => binary.shutDownLimit = const Duration(milliseconds: 100);

    /// Whether [future] has completed by now.
    Future<bool> isDone(Future<void> future) async {
      var done = false;
      unawaited(future.then((_) => done = true));
      await pumpEventQueue();
      return done;
    }

    /// A start that fails.
    Future<void> refusedStart() =>
        expectLater(desktop.start(), throwsA(isA<Exception>()));

    test('it completes once TorrServer has ended by itself', () async {
      await desktop.start();
      final process = processes.started.single..runsOn = true;

      final shutDown = desktop.shutDown();
      expect(await isDone(shutDown), isFalse, reason: 'it still stops');
      expect(process.stdinClosed, isTrue);

      process.end();
      await shutDown;
      expect(process.killed, isFalse);
      expect(processes.running, isEmpty);
      expect(desktop.authToken, isNull);
    });

    test('it waits for the process itself, not for the end of its output '
        'alone', () async {
      await desktop.start();
      final process = processes.started.single..exitsLate = true;

      final shutDown = desktop.shutDown();
      expect(await isDone(shutDown), isFalse, reason: 'it holds its binary');
      expect(process.outputEnded, isTrue);

      process.letGo();
      await shutDown;
      expect(process.killed, isFalse);
    }, skip: Platform.isLinux ? 'a detached process has no exit code' : null);

    test('nothing starts it again, while it still runs or after', () async {
      await desktop.start();

      final shutDown = desktop.shutDown();
      expect(desktop.isShutDown, isTrue);
      expect(processes.running, hasLength(1));
      await refusedStart();
      await shutDown;
      await refusedStart();

      expect(processes.started, hasLength(1));
    });

    test("a process that doesn't answer is killed for good", () async {
      hurry();
      await desktop.start();
      processes.started.single.runsOn = true;

      await desktop.shutDown();

      expect(processes.started.single.killedWith, ProcessSignal.sigkill);
      expect(processes.running, isEmpty);
    });

    test('one that outlives its kill holds it up no longer than its '
        'limit', () async {
      hurry();
      await desktop.start();
      processes.started.single
        ..runsOn = true
        ..diesLate = true;

      await desktop.shutDown().timeout(const Duration(seconds: 10));
      expect(processes.started.single.killed, isTrue);
    });

    test(
      'one that has yet to say its port ends, and its start fails',
      () async {
        final running = Completer<FakeProcess>();
        processes.onStart = running.complete;
        final starting = refusedStart();
        await running.future;

        await desktop.shutDown();

        expect(processes.running, isEmpty);
        await starting;
        expect(processes.started, hasLength(1));
      },
    );

    test('one that says its port during the shutdown is not handed '
        'out', () async {
      final running = Completer<FakeProcess>();
      processes.onStart = running.complete;
      final starting = refusedStart();
      final process = await running.future
        ..runsOn = true;

      final shutDown = desktop.shutDown();
      process.say('TORRSERVER 47800');
      await starting;

      process.end();
      await shutDown;
      expect(processes.running, isEmpty);
      expect(desktop.authToken, isNull);
    });

    test('a process the system still starts is killed as it comes', () async {
      final held = processes.holdStart = Completer<void>();
      final starting = refusedStart();
      // The binary is installed: the process is asked for next.
      while (!File(
        p.join(support.path, TorrServerBinary.binaryName!),
      ).existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await pumpEventQueue();

      final shutDown = desktop.shutDown();
      expect(await isDone(shutDown), isFalse, reason: 'it may still come');
      held.complete();
      await shutDown;

      await starting;
      expect(processes.running, isEmpty);
    });

    test('a start that still readies the binary writes and starts '
        'nothing', () async {
      hurry();
      final held = processes.holdPs = Completer<void>();
      final starting = refusedStart();
      await pumpEventQueue();

      // The look for old servers hangs: it is not waited for forever.
      await desktop.shutDown();
      held.complete();
      await starting;

      expect(processes.started, isEmpty);
      expect(support.listSync(), isEmpty);
    });

    test("a stop that hangs doesn't hold it up", () async {
      hurry();
      desktop = FlutterTorrentServerDesktop(
        process: TorrServerProcess(
          binary,
          stopGrace: const Duration(minutes: 1),
        ),
      );
      await desktop.start();
      final process = processes.started.single..runsOn = true;
      final stopping = desktop.stop();
      await process.stdinDone;

      await desktop.shutDown();
      expect(processes.running, isEmpty);
      await stopping;
    });

    test('a second call waits for the same end, and a later one completes at '
        'once', () async {
      await desktop.start();
      final process = processes.started.single..runsOn = true;

      final first = desktop.shutDown();
      final second = desktop.shutDown();
      expect(await isDone(second), isFalse);
      process.end();
      await first;
      await second;

      expect(await isDone(desktop.shutDown()), isTrue);
    });

    test('with nothing running it completes at once, and looks for '
        'nothing', () async {
      expect(await isDone(desktop.shutDown()), isTrue);
      expect(processes.events, isEmpty);

      await refusedStart();
      expect(processes.events, isEmpty);
      expect(support.listSync(), isEmpty);
    });
  });

  group('on Android and iOS', () {
    late MethodChannelFlutterTorrentServer platform;
    late List<String> calls;

    /// Holds the native answer to the call of this name.
    late Map<String, Completer<void>> held;
    Object? stopError;

    setUp(() {
      platform = MethodChannelFlutterTorrentServer();
      calls = [];
      held = {};
      stopError = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(platform.methodChannel, (call) async {
            calls.add(call.method);
            await held[call.method]?.future;
            if (call.method != 'stop') return {'port': 1, 'token': 'a' * 64};
            if (stopError case final error?) throw error;
            return null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(platform.methodChannel, null),
    );

    test('it stops TorrServer once, and no start reaches the native side '
        'after it', () async {
      await platform.start();

      await Future.wait([platform.shutDown(), platform.shutDown()]);
      await platform.shutDown();
      await expectLater(platform.start(), throwsA(isA<Exception>()));

      expect(calls, ['start', 'stop']);
      expect(platform.authToken, isNull);
    });

    test('it never throws, and waits no longer than its limit', () async {
      stopError = PlatformException(code: 'STOP_ERROR');
      await platform.shutDown();

      final other = MethodChannelFlutterTorrentServer()
        ..shutDownLimit = const Duration(milliseconds: 50);
      held['stop'] = Completer<void>();
      await other.shutDown().timeout(const Duration(seconds: 10));
      expect(calls, ['stop', 'stop']);
      held['stop']!.complete();
    });

    test('a start under way fails, and leaves no token', () async {
      held['start'] = Completer<void>();
      final starting = expectLater(platform.start(), throwsA(isA<Exception>()));
      final shutDown = platform.shutDown();
      held['start']!.complete();

      await starting;
      await shutDown;
      expect(platform.authToken, isNull);
    });

    test('a start that still looks for its server ends', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final before = FlutterTorrentServerPlatform.instance;
      FlutterTorrentServerPlatform.instance = platform;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        FlutterTorrentServerPlatform.instance = before;
      });
      // Nothing listens on port 1: the start looks for half a minute.
      final starting = expectLater(
        FlutterTorrentServer().start(),
        throwsA(
          isA<Exception>().having((e) => '$e', 'why', contains('stopped')),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));

      await platform.shutDown();
      await starting.timeout(const Duration(seconds: 10));
    });
  });
}
