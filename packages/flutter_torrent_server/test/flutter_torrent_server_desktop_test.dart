import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_desktop.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_platform_interface.dart';
import 'package:flutter_torrent_server/torrserver_binary.dart';
import 'package:flutter_torrent_server/torrserver_process.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

import 'fake_processes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const magnet = 'magnet:?xt=urn:btih:abc';
  final hash = 'ab' * 20;

  late Directory support;
  late FakeProcesses processes;
  late List<http.Request> requests;
  late TorrServerBinary binary;
  late FlutterTorrentServerDesktop desktop;

  /// TorrServer refuses every call, whatever token it carries.
  late bool refuses;

  FlutterTorrentServerDesktop newDesktop({
    Duration stopGrace = const Duration(seconds: 3),
  }) =>
      FlutterTorrentServerDesktop(
          process: TorrServerProcess(
            binary = TorrServerBinary(
              processes: processes,
              supportDirectory: () async => support,
              loadAsset: (_) async => ByteData(8),
            ),
            stopGrace: stopGrace,
          ),
        )
        // TorrServer answers 401 on /torrents unless the request carries the
        // token its process was started with, so a call that forgets it fails
        // here as it does on a real desktop.
        ..httpClient = MockClient((request) async {
          requests.add(request);
          final sent =
              request.headers[FlutterTorrentServerPlatform.authTokenHeader];
          final taken =
              processes.starts.last.environment!['TORRSERVER_AUTH_TOKEN'];
          return refuses || sent == null || sent != taken
              ? http.Response('', 401)
              : http.Response(jsonEncode({'hash': hash}), 200);
        });

  setUp(() {
    support = Directory.systemTemp.createTempSync('torrserver desktop');
    processes = FakeProcesses();
    requests = [];
    refuses = false;
    desktop = newDesktop();
  });

  tearDown(() => support.deleteSync(recursive: true));

  test('a start that fails says so when the old servers could not be listed, '
      'and only then', () async {
    processes.onStart = (process) => process.end();
    Future<String> error() async {
      try {
        await desktop.start();
      } on Exception catch (e) {
        return '$e';
      }
      return 'it started';
    }

    expect(await error(), endsWith('it ended before its port line'));

    // They are listed once, before the binary is put in its place: a start after
    // that has the same old ones in its way.
    desktop = newDesktop();
    processes.psError = const ProcessException('/bin/ps', [], 'refused', 5);
    for (var i = 0; i < 2; i++) {
      expect(
        await error(),
        allOf(
          contains('it ended before its port line'),
          contains('could not be listed'),
          contains('refused'),
        ),
      );
    }
  });

  /// A call while nothing runs fails, and doesn't go to the port of the last
  /// one: another program may have it by now.
  Future<void> expectNothingAt(int port) async {
    requests.clear();
    await expectLater(desktop.addTorrent(magnet), throwsA(isA<Exception>()));
    expect([for (final request in requests) request.url.port], [isNot(port)]);
  }

  /// Each look for servers an earlier run left behind.
  List<String> looks() => [
    for (final event in processes.events)
      if (event.startsWith('/bin/ps')) event,
  ];

  /// Each process ended by its id, as a leftover is.
  List<String> kills() => [
    for (final event in processes.events)
      if (event.startsWith('kill')) event,
  ];

  test('nothing runs until it is asked for', () async {
    expect(desktop.authToken, isNull);
    await desktop.stop();
    await pumpEventQueue();

    expect(processes.events, isEmpty);
    expect(requests, isEmpty);
  });

  test("a start runs TorrServer, and the app's calls reach it with its "
      'token', () async {
    expect(await desktop.start(), 47800);
    final start = processes.starts.single;
    expect(start.arguments, ['-app', '-d', support.path]);
    expect(desktop.authToken, start.environment!['TORRSERVER_AUTH_TOKEN']);
    expect(desktop.authToken, matches(RegExp(r'^[0-9a-f]{64}$')));

    // A second start finds it running.
    expect(await desktop.start(), 47800);
    expect(processes.started, hasLength(1));

    expect(await desktop.addTorrent(magnet), hash);
    expect((await desktop.getTorrentStatus(hash))['hash'], hash);
    expect(
      [for (final request in requests) '${request.method} ${request.url}'],
      [
        'POST http://127.0.0.1:47800/torrents',
        'POST http://127.0.0.1:47800/torrents',
      ],
    );
  });

  test('a call TorrServer refuses is an error', () async {
    await desktop.start();
    refuses = true;

    await expectLater(desktop.addTorrent(magnet), throwsA(isA<Exception>()));
    await expectLater(
      desktop.getTorrentStatus(hash),
      throwsA(isA<Exception>()),
    );
  });

  test('a stop ends it, and the next start runs a new one', () async {
    await desktop.start();
    final first = desktop.authToken;
    await desktop.stop();

    expect(processes.started.single.stdinClosed, isTrue);
    expect(desktop.authToken, isNull);
    await expectNothingAt(47800);

    processes.torrServerPort = 47801;
    expect(await desktop.start(), 47801);
    expect(desktop.authToken, isNot(first));
  });

  test(
    'a stop that hangs is ended, and the next start runs a new one',
    () async {
      desktop = newDesktop(stopGrace: const Duration(milliseconds: 50));
      await desktop.start();
      processes.started.single.runsOn = true;

      await desktop.stop();
      expect(processes.started.single.killedWith, ProcessSignal.sigkill);
      expect(desktop.authToken, isNull);

      processes.torrServerPort = 47801;
      expect(await desktop.start(), 47801);
      expect(processes.started, hasLength(2));
    },
  );

  test('a start during its stop waits for it', () async {
    await desktop.start();
    final first = processes.started.single..runsOn = true;
    final stopping = desktop.stop();
    processes.torrServerPort = 47801;
    final starting = desktop.start();
    await first.stdinDone;
    // Whatever a start that didn't wait would do before it starts a process.
    await binary.ready();
    await pumpEventQueue();
    expect(processes.started, hasLength(1), reason: 'it holds the database');

    first.end();
    await stopping;
    expect(await starting, 47801);
  });

  test('a stop during its start waits for it and ends it, and a start after '
      'that runs a new one', () async {
    // 47800 for the first process, 47801 for the second.
    processes.onStart = (process) =>
        process.say('TORRSERVER ${40800 + process.pid}');
    final starting = desktop.start();
    final stopping = desktop.stop();
    final next = desktop.start();

    expect(await starting, 47800);
    await stopping;
    expect(processes.started.first.stdinClosed, isTrue);
    expect(await next, 47801);
    expect(processes.started.last.stdinClosed, isFalse);
  });

  test('one that dies leaves no token, and the next start runs a new '
      'one', () async {
    await desktop.start();
    processes.started.single.end();
    await pumpEventQueue();
    expect(desktop.authToken, isNull);
    await expectNothingAt(47800);

    processes.torrServerPort = 47801;
    expect(await desktop.start(), 47801);
  });

  // A second look would find the server that plays, and end it.
  group('what an earlier run left behind is looked for once', () {
    test('though TorrServer dies and starts again', () async {
      // v2.9.1's helper, still running after the update.
      processes.running[4242] =
          '${p.join(support.path, TorrServerBinary.binaryName!)} -loader '
          '-d ${support.path}';

      await desktop.start();
      // The look that found it, and one that it was gone after.
      expect(looks(), hasLength(2));
      processes.started.single.end();
      await pumpEventQueue();
      await desktop.start();

      expect(looks(), hasLength(2));
      expect(kills(), ['kill 4242']);
      expect(processes.running.keys, [7001]);
    });

    test('though two starts are asked for at the same time', () async {
      final look = processes.holdPs = Completer<void>();
      final both = [desktop.start(), desktop.start()];
      while (processes.events.isEmpty) {
        await pumpEventQueue();
      }
      look.complete();

      expect(await Future.wait(both), [47800, 47800]);
      expect(looks(), hasLength(1));
      expect(kills(), isEmpty);
      expect(processes.started, hasLength(1));
    });
  }, skip: Platform.isWindows);
}
