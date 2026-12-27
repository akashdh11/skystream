import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/torrserver_binary.dart';
import 'package:path/path.dart' as p;

import 'fake_processes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late FakeProcesses processes;
  late int loads;

  /// The processes that still ran when the binary was about to be replaced.
  late List<int> leftAtInstall;
  late TorrServerBinary binary;
  late String ours;

  setUp(() {
    // A space in it, as in macOS's Application Support.
    support = Directory.systemTemp.createTempSync('torrserver binary');
    processes = FakeProcesses();
    loads = 0;
    binary = TorrServerBinary(
      processes: processes,
      supportDirectory: () async => support,
      leftoverGrace: const Duration(milliseconds: 500),
      loadAsset: (_) async {
        loads += 1;
        leftAtInstall = processes.running.keys.toList();
        return ByteData(8);
      },
    );
    ours = p.join(support.path, TorrServerBinary.binaryName!);
  });

  tearDown(() => support.deleteSync(recursive: true));

  /// The commands and ends in [FakeProcesses.events] that begin with [start].
  List<String> events(String start) => [
    for (final event in processes.events)
      if (event.startsWith(start)) event,
  ];

  test('a second start does not read the binary again', () async {
    await binary.ready();
    await binary.ready();
    expect(loads, 1, reason: 'its 13 MB are read once a run');
  });

  test(
    'a binary that changed since the run installed it is installed again',
    () async {
      await binary.ready();
      final file = File(ours)..writeAsBytesSync(List.filled(5, 7));

      await binary.ready();
      expect(file.readAsBytesSync(), List.filled(8, 0));
    },
  );

  test('a binary byte for byte the asset is left as it is', () async {
    File(ours).writeAsBytesSync(List.filled(8, 0));

    await binary.ready();

    expect(processes.events.where((e) => e.contains('chmod')), isEmpty);
  });

  // An update's binary can have the size of the one before it.
  test('one of the same size but other bytes is copied', () async {
    final file = File(ours)..writeAsBytesSync(List.filled(8, 7));

    await binary.ready();
    expect(file.readAsBytesSync(), List.filled(8, 0));
    if (!Platform.isWindows) {
      expect(processes.events, contains('/bin/chmod +x $ours.new'));
      expect(File('$ours.new').existsSync(), isFalse);
    }
  });

  // What a Mac starts from a file that was changed while a process ran it is
  // killed at once, at every start, although the file is byte for byte right.
  test("a new one takes the old one's place, and isn't written into "
      'it', () async {
    final old = File(ours)..writeAsBytesSync(List.filled(8, 7));
    final held = old.openSync();
    addTearDown(held.closeSync);

    await binary.ready();
    expect(held.readSync(16), List.filled(8, 7));
    expect(old.readAsBytesSync(), List.filled(8, 0));
  }, skip: Platform.isWindows);

  test('one of another size is copied', () async {
    final file = File(ours)..writeAsBytesSync(List.filled(5, 7));

    await binary.ready();
    expect(file.readAsBytesSync(), List.filled(8, 0));
  });

  test(
    'a start ends the processes that run our own binary, and nothing else',
    () async {
      final name = TorrServerBinary.binaryName!;
      processes.running.addAll({
        // Ours, left running by a run that crashed: this version's, and an
        // older one's.
        4240: '$ours -app -d ${support.path}',
        4241: '$ours -p 8090 -d ${support.path}',
        // v2.9.1's helper, still running after the update.
        4242: '$ours -loader -d ${support.path}',
        // The user's own TorrServer, under the release's own file name.
        4243: '/opt/torrserver/$name -p 8090',
        // Another SkyStream's (the test build's), from its own folder.
        4244: '${support.path}.cs3mvp/$name -loader -d ${support.path}.cs3mvp',
        // A program that only names our binary.
        4245: '/usr/bin/less $ours',
      });
      // As it is when they are ended: they hold the binary and the database.
      File(ours).writeAsBytesSync([1]);

      await binary.ready();

      expect(events('kill'), [
        'kill 4240',
        'kill 4241',
        'kill 4242',
      ], reason: 'only the processes running our binary: ${processes.events}');
      expect(
        processes.events.last,
        '/bin/chmod +x $ours.new',
        reason: 'they are gone before their binary is replaced',
      );
    },
    skip: Platform.isWindows,
  );

  group('a leftover that takes its time', () {
    setUp(() {
      File(ours).writeAsBytesSync([1]);
      processes.running[4242] = '$ours -loader -d ${support.path}';
      processes.deaf.add(4242);
    });

    test('is waited for', () async {
      final end = Timer(
        const Duration(milliseconds: 250),
        () => processes.running.remove(4242),
      );
      addTearDown(end.cancel);

      await binary.ready();
      expect(leftAtInstall, isEmpty);
      expect(events('kill'), ['kill 4242']);
    });

    test('is killed in the end', () async {
      await binary.ready();
      expect(leftAtInstall, isEmpty);
      expect(events('kill'), ['kill 4242', 'kill -9 4242']);
    });
  }, skip: Platform.isWindows);

  test('two starts at the same time share one look and one install', () async {
    final look = processes.holdPs = Completer<void>();
    final both = [binary.ready(), binary.ready()];
    while (processes.events.isEmpty) {
      await pumpEventQueue();
    }
    await pumpEventQueue();
    expect(loads, 0, reason: 'neither goes on before the look is over');
    look.complete();

    await Future.wait(both);
    expect(events('/bin/ps'), hasLength(1));
    expect(loads, 1);
  }, skip: Platform.isWindows);

  test('tools run by full path', () async {
    File(ours).writeAsBytesSync([1]);

    await binary.ready();

    expect(processes.events, contains('/bin/ps -A -ww -o pid=,args='));
    expect(processes.events, contains('/bin/chmod +x $ours.new'));
    expect(
      [...events('ps '), ...events('chmod '), ...events('powershell ')],
      isEmpty,
      reason: "a tool found on PATH can be anyone's",
    );
    expect(
      TorrServerBinary.powershellFor({'SystemRoot': r'D:\Windows'}),
      r'D:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe',
    );
    expect(
      TorrServerBinary.powershellFor(const {}),
      r'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe',
    );
  }, skip: Platform.isWindows);

  // Dart collects any child of the app while it waits on one of its own, and a
  // native library that runs a helper then waits for it forever: the Linux
  // player froze (2026-10-03). The process must not be the app's child, and its
  // output and kill() must still work.
  test("on Linux, the process is not the app's child", () async {
    final server = await TorrServerBinary.startProcess('/bin/sh', [
      '-c',
      r'echo $$; exec sleep 30',
    ]);
    addTearDown(server.kill);
    final serverId = int.parse(
      (await server.stdout.transform(utf8.decoder).first).trim(),
    );
    final parent =
        (Process.runSync('/bin/ps', ['-o', 'ppid=', '-p', '$serverId']).stdout
                as String)
            .trim();
    expect(int.parse(parent), isNot(pid));
    expect(server.kill(), isTrue);
  }, skip: !Platform.isLinux);

  group('the processes running a binary', () {
    test('are read from ps by their full path', () async {
      final sleeper = await Process.start('/bin/sleep', ['30']);
      addTearDown(sleeper.kill);
      final fresh = TorrServerBinary();
      expect(await fresh.serversRunning('/bin/sleep'), contains(sleeper.pid));
      expect(
        await fresh.serversRunning('/bin/slee'),
        isNot(contains(sleeper.pid)),
      );
    }, skip: Platform.isWindows);

    test('on Windows, by their path in PowerShell', () {
      expect(
        TorrServerBinary.windowsServersQuery(
          r"C:\Users\O'Brien\AppData\Roaming\dev.akash\SkyStream\TorrServer-windows-amd64.exe",
        ),
        r"Get-Process -Name 'TorrServer-windows-amd64'"
        r' -ErrorAction SilentlyContinue'
        r" | Where-Object { $_.Path -eq 'C:\Users\O''Brien\AppData\Roaming\dev.akash\SkyStream\TorrServer-windows-amd64.exe' }"
        r' | ForEach-Object { $_.Id }',
      );
    });
  });
}
