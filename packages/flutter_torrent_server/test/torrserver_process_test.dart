import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/torrserver_binary.dart';
import 'package:flutter_torrent_server/torrserver_process.dart';
import 'package:path/path.dart' as p;

import 'fake_processes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late FakeProcesses processes;
  late TorrServerBinary binary;
  late TorrServerProcess torrServer;

  setUp(() {
    // A space in it, as in macOS's Application Support.
    support = Directory.systemTemp.createTempSync('torrserver process');
    processes = FakeProcesses();
    binary = TorrServerBinary(
      processes: processes,
      supportDirectory: () async => support,
      loadAsset: (_) async => ByteData(8),
    );
    torrServer = TorrServerProcess(binary);
  });

  tearDown(() => support.deleteSync(recursive: true));

  /// Lines that are not `TORRSERVER <port>`.
  const nonsense = [
    '2026/12/22 04:35:06 Check web port 0',
    'TORRSERVER',
    'TORRSERVER port',
    'TORRSERVER 0',
    'TORRSERVER 65536',
    'TORRSERVER 99999999999999999999',
    'TORRSERVER 47999 and more',
    'the TORRSERVER 47999',
  ];

  test('TorrServer runs by itself, with its folder on the command line and '
      'its token in the environment', () async {
    final endpoint = await torrServer.start();

    final start = processes.starts.single;
    expect(start.binary, p.join(support.path, TorrServerBinary.binaryName!));
    expect(File(start.binary).readAsBytesSync(), List.filled(8, 0));
    // The token is not on it: argv is readable by every process on the
    // machine via `ps`.
    expect(start.arguments, ['-app', '-d', support.path]);
    expect(endpoint.port, 47800);
    expect(endpoint.token, start.environment!['TORRSERVER_AUTH_TOKEN']);
    expect(endpoint.token, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(torrServer.endpoint, same(endpoint));

    expect(await torrServer.start(), same(endpoint));
    expect(processes.started, hasLength(1), reason: 'one that runs is kept');
    expect(processes.started.single.logIsRead, isTrue);
  });

  test('its port comes from its TORRSERVER line and no other', () async {
    processes.onStart = (process) {
      nonsense.forEach(process.say);
      // Bytes that are no text, in one piece with the line's beginning, and
      // the line itself in two.
      process.writeBytes([0xff, 0x0a, ...'TORRSER'.codeUnits]);
      process.write('VER 47801\n');
      process.say('TORRSERVER 47999');
    };

    expect((await torrServer.start()).port, 47801);
    await pumpEventQueue();
    expect(torrServer.endpoint!.port, 47801);
  });

  for (final (name, lines) in [
    ('never prints its line', const <String>[]),
    ('prints nonsense', nonsense),
  ]) {
    test('one that $name is killed at the limit, and the next start begins '
        'afresh', () async {
      torrServer = TorrServerProcess(
        binary,
        startTimeout: const Duration(milliseconds: 50),
      );
      processes.onStart = (process) => lines.forEach(process.say);

      await expectLater(torrServer.start(), throwsA(isA<Exception>()));
      expect(processes.started.single.killedWith, ProcessSignal.sigkill);
      expect(torrServer.endpoint, isNull);

      processes.onStart = null;
      expect((await torrServer.start()).port, 47800);
    });
  }

  test('one that ends before its line fails the start at once, and the next '
      'begins afresh', () async {
    processes.onStart = (process) => process
      ..say('flag provided but not defined: -app')
      ..end();

    await expectLater(torrServer.start(), throwsA(isA<Exception>()));
    expect(torrServer.endpoint, isNull);

    processes.onStart = null;
    expect((await torrServer.start()).port, 47800);
    expect(processes.started, hasLength(2));
  });

  test('one that dies leaves no address and no token, and the next start '
      'begins afresh', () async {
    final first = await torrServer.start();
    processes.started.single.end();
    await pumpEventQueue();
    expect(torrServer.endpoint, isNull);

    processes.torrServerPort = 47801;
    final second = await torrServer.start();
    expect(second.port, 47801);
    expect(second.token, isNot(first.token));
  });

  test('one that dies with its line leaves none either', () async {
    // Without a newline the line comes only with the end, in one go.
    processes.onStart = (process) => process
      ..write('TORRSERVER 47800')
      ..end();

    await torrServer.start();
    await pumpEventQueue();
    expect(torrServer.endpoint, isNull);
  });

  test('a stop closes its stdin and waits for its end', () async {
    await torrServer.start();
    final process = processes.started.single..runsOn = true;

    var stopped = false;
    final stopping = torrServer.stop().then((_) => stopped = true);
    await process.stdinDone;
    await pumpEventQueue();
    expect(torrServer.endpoint, isNull);
    expect(stopped, isFalse, reason: 'it still holds the database');

    process.end();
    await stopping;
    expect(process.killed, isFalse);
  });

  // It takes its port off the router in that time: killed in the middle of it,
  // it would leave the port mapped for good.
  test('a stop gives it longer to end than it gives itself', () {
    final main = File('go_src/cmd/torrserver/main.go').readAsStringSync();
    final its = RegExp(
      r'^const stopLimit = (\d+) \* time\.Second$',
      multiLine: true,
    ).firstMatch(main)!;
    expect(
      torrServer.stopGrace,
      greaterThan(Duration(seconds: int.parse(its[1]!))),
    );
  });

  // `-app` takes a SIGTERM as it takes its stdin's end: a stop that hangs
  // would hang on.
  test('one whose stop hangs is killed after the grace, for good, and the next '
      'start runs a new one', () async {
    torrServer = TorrServerProcess(
      binary,
      stopGrace: const Duration(milliseconds: 50),
    );
    await torrServer.start();
    final process = processes.started.single..runsOn = true;

    await torrServer.stop();
    expect(process.stdinClosed, isTrue);
    expect(process.killedWith, ProcessSignal.sigkill);

    processes.torrServerPort = 47801;
    expect((await torrServer.start()).port, 47801);
    expect(processes.started, hasLength(2));
  });

  test('a start that failed has let go of the database', () async {
    torrServer = TorrServerProcess(
      binary,
      startTimeout: const Duration(milliseconds: 50),
      stopGrace: const Duration(minutes: 1),
    );
    processes.onStart = (process) => process.diesLate = true;
    var failed = false;
    final starting = torrServer.start().then<void>(
      (_) {},
      onError: (Object _) {
        failed = true;
      },
    );
    while (!processes.events.contains('kill 7000')) {
      await pumpEventQueue();
    }
    expect(failed, isFalse, reason: 'its process still holds the database');

    processes.started.single.end();
    await starting;
    expect(failed, isTrue);
  });

  test('one that outlives its kill holds no stop up, and its end takes '
      'nothing from the next', () async {
    torrServer = TorrServerProcess(
      binary,
      stopGrace: const Duration(milliseconds: 50),
    );
    await torrServer.start();
    final first = processes.started.single
      ..runsOn = true
      ..diesLate = true;
    await torrServer.stop();
    expect(first.killed, isTrue);

    final next = await torrServer.start();
    first.end();
    await pumpEventQueue();
    expect(torrServer.endpoint, same(next));
  });

  test('a start during a stop waits for it', () async {
    await torrServer.start();
    final first = processes.started.single..runsOn = true;
    final stopping = torrServer.stop();
    processes.torrServerPort = 47801;
    final starting = torrServer.start();
    await first.stdinDone;
    // Whatever a start that didn't wait would do before it starts a process.
    await binary.ready();
    await pumpEventQueue();
    first.end();

    await stopping;
    expect((await starting).port, 47801);
    expect(processes.events.where((e) => e.startsWith(RegExp('start|end'))), [
      'start 7000',
      'end 7000',
      'start 7001',
    ]);
  });

  test('a stop during a start waits for it', () async {
    final running = Completer<FakeProcess>();
    processes.onStart = running.complete;
    final starting = torrServer.start();
    final process = await running.future;

    final stopping = torrServer.stop();
    await pumpEventQueue();
    expect(process.stdinClosed, isFalse, reason: 'it is still starting');

    process.say('TORRSERVER 47800');
    expect((await starting).port, 47800);
    await stopping;
    expect(process.stdinClosed, isTrue);
    expect(torrServer.endpoint, isNull);
  });

  test('why it did not start is the one line of its log that reaches the '
      'app\'s', () async {
    final said = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => said.add(message);
    addTearDown(() => debugPrint = print);
    const why = 'TorrServer did not start: cannot open /a/config.db: timeout';
    processes.onStart = (process) => process
      ..log('2026/12/22 04:35:06 PublicIp4: 203.0.113.7')
      ..log(why)
      ..end();

    await expectLater(
      torrServer.start(),
      throwsA(
        isA<Exception>().having((e) => '$e', 'its text', 'Exception: $why'),
      ),
    );
    await pumpEventQueue();
    expect(said, contains(why));
    expect(said.where((line) => line!.contains('203.0.113.7')), isEmpty);
  });

  test('the app\'s log has neither its token nor what it logs: torrents and '
      'this machine\'s addresses', () async {
    final said = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => said.add(message);
    addTearDown(() => debugPrint = print);
    processes.onStart = (process) => process
      ..log('2026/12/22 04:35:06 PublicIp4: 203.0.113.7')
      ..say('2026/12/22 04:35:06 Local IPs: [192.0.2.7]')
      ..say('TORRSERVER 47800')
      ..log('2026/12/22 04:35:07 add torrent magnet:?xt=urn:btih:abc');

    said.add('${await torrServer.start()}');
    await torrServer.stop();
    processes.onStart = (process) => process.end();
    try {
      await torrServer.start();
      fail('it started');
    } on Exception catch (e) {
      said.add('$e');
    }

    expect(said, isNotEmpty);
    for (final (what, text) in [
      ('its public address', '203.0.113.7'),
      ('a local address', '192.0.2.7'),
      ('a torrent', 'magnet:'),
      for (final start in processes.starts)
        ('a token', start.environment!['TORRSERVER_AUTH_TOKEN']!),
    ]) {
      expect(said.any((line) => line!.contains(text)), isFalse, reason: what);
    }
  });
}
