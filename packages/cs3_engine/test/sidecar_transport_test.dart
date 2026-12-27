import 'dart:io';
import 'dart:isolate';

import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// The desktop engine's `java` process, played by a Dart script the `java`
/// stand-in runs. It speaks the protocol on its standard streams, as the
/// engine's Main.kt does: one request per input line, answered by id, and
/// events as lines without one. It answers:
/// - `hello`: `{pid, args}`, its process id and the arguments `java` was given;
/// - `wait`: `{n}`, after `ms` milliseconds;
/// - `emit`: writes its params as an event, then a line that isn't the
///   protocol's, then answers `true`;
/// - `lastEvent`: exits at once, and a process it started writes one more
///   event to its output a moment later, so the line comes after the exit
///   code;
/// - `holdOutput`: exits at once, and a process it started holds its output
///   open for 10 s (its id in `holder.pid`).
///
/// When its input ends it finishes the requests it is running, for at most
/// 5 s, then exits, as the engine does.
const _engine = r'''
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final running = <Future<void>>{};
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen(
    (line) {
      final request = handle(args, jsonDecode(line) as Map<String, dynamic>);
      running.add(request);
      request.whenComplete(() => running.remove(request));
    },
    onDone: () async {
      await Future.wait(running).timeout(
        const Duration(seconds: 5),
        onTimeout: () => [],
      );
      exit(0);
    },
  );
}

Future<void> handle(List<String> args, Map<String, dynamic> request) async {
  final params = request['params'] as Map<String, dynamic>;
  void answer(Object? result) =>
      stdout.writeln(jsonEncode({'id': request['id'], 'result': result}));
  switch (request['method']) {
    case 'hello':
      answer({'pid': pid, 'args': args});
    case 'wait':
      await Future<void>.delayed(Duration(milliseconds: params['ms'] as int));
      answer({'n': params['n']});
    case 'emit':
      stdout.writeln(jsonEncode(params));
      stdout.writeln('a plugin printing to stdout');
      answer(true);
    case 'lastEvent':
      await Process.start('/bin/sh', [
        '-c',
        r"""sleep 0.3; echo '{"event":"last","text":"bye"}'""",
      ], mode: ProcessStartMode.inheritStdio);
      await stdout.flush();
      exit(3);
    case 'holdOutput':
      final holder = await Process.start('/bin/sleep', [
        '10',
      ], mode: ProcessStartMode.inheritStdio);
      final folder = File(Platform.script.toFilePath()).parent.path;
      File('$folder/holder.pid').writeAsStringSync('${holder.pid}');
      await stdout.flush();
      exit(3);
  }
}
''';

/// Ends the client's worker from inside: a parser runs there.
Object? _exitWorker(Map<String, dynamic> _) => Isolate.exit();

void main() {
  late Directory dir;
  late String java;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('cs3_sidecar_transport_');
    final script = File('${dir.path}/engine.dart')..writeAsStringSync(_engine);
    // `flutter test` names the SDK it runs from; its Dart runs the script.
    final dart =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
    final file = File('${dir.path}/java')
      ..writeAsStringSync('#!/bin/sh\nexec "$dart" "${script.path}" "\$@"\n');
    Process.runSync('chmod', ['+x', file.path]);
    java = file.path;
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<Cs3Client> start({List<String> jvmFlags = kCs3DesktopJvmFlags}) async {
    final client = await Cs3Client.start(
      dataDir: dir.path,
      java: java,
      jvmFlags: jvmFlags,
    );
    addTearDown(client.close);
    return client;
  }

  Future<Map<String, dynamic>> hello(Cs3Client client) async =>
      (await client.request('hello', {}).result)! as Map<String, dynamic>;

  bool alive(int pid) => Process.runSync('kill', ['-0', '$pid']).exitCode == 0;

  test(
    "java gets the engine's flags before -cp",
    () async {
      final args = (await hello(await start()))['args'] as List<dynamic>;
      expect(args.take(3), kCs3DesktopJvmFlags);
      // The serial collector, a heap one full collection shrinks all the way,
      // and a floor of 64 MB for it to shrink to, as iOS's VM has (Ruling
      // 2F-87); no -Xmx.
      expect(kCs3DesktopJvmFlags, [
        '-XX:+UseSerialGC',
        '-XX:-ShrinkHeapInSteps',
        '-Xms64m',
      ]);
      expect(args[3], '-cp');
      expect(args.skip(5), [
        'dev.akash.cs3engine.jvm.MainKt',
        '--stdio',
        dir.path,
      ]);

      final own = (await hello(await start(jvmFlags: ['-Xmx1g'])))['args'];
      expect((own as List<dynamic>).take(2), ['-Xmx1g', '-cp']);
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test("a java that can't start fails start with JavaNotFound", () async {
    await expectLater(
      Cs3Client.start(dataDir: dir.path, java: '${dir.path}/no-such-java'),
      throwsA(
        isA<Cs3EngineException>()
            .having((e) => e.type, 'type', 'JavaNotFound')
            .having((e) => e.message, 'message', contains('Java 17')),
      ),
    );
  }, skip: Platform.isWindows);

  test(
    'requests are answered by id',
    () async {
      final client = await start();
      // Answered in the reverse order of asking.
      final requests = [
        for (var n = 0; n < 5; n++)
          client.request('wait', {'ms': (5 - n) * 40, 'n': n}),
      ];
      expect(await Future.wait(requests.map((r) => r.result)), [
        for (var n = 0; n < 5; n++) {'n': n},
      ]);
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    "the engine's events reach the root isolate from inside the worker",
    () async {
      final client = await start();
      final event = client.events.first;
      await client.request('emit', {'event': 'toast', 'text': 'hi'}).result;
      expect(await event, {'event': 'toast', 'text': 'hi'});
      // A line that isn't the protocol's ends nothing.
      expect(await client.request('wait', {'ms': 0, 'n': 7}).result, {'n': 7});
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  // On macOS and Windows its exit code comes on its own, in no set order with
  // its last lines (Linux's detached engine ends when its output closes).
  test(
    "the engine's last line, read after its exit code, still reaches the root",
    () async {
      final client = await start();
      final last = client.events.firstWhere((e) => e['event'] == 'last');
      await expectLater(
        client.request('lastEvent', {}).result,
        throwsA(isA<StateError>()),
      );
      expect(await last, {'event': 'last', 'text': 'bye'});
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    "a process holding the engine's output open delays its end 2 s at most",
    () async {
      final client = await start();
      await hello(client);
      final ending = Stopwatch()..start();
      await expectLater(
        client.request('holdOutput', {}).result,
        throwsA(isA<StateError>()),
      );
      final holder = int.parse(
        File('${dir.path}/holder.pid').readAsStringSync(),
      );
      addTearDown(() => Process.killPid(holder));
      await client.exited;
      expect(ending.elapsed, lessThan(const Duration(seconds: 6)));
    },
    // Detached, on Linux, the engine's end is its output closing.
    skip: Platform.isWindows || Platform.isLinux,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  // facts-engine §9: whether java outlives a worker that dies without closing
  // it. Its pipes close only once the dead worker's objects are collected,
  // seconds later, so the client ends it.
  test(
    "the worker's death ends java within 5 s",
    () async {
      final client = await start();
      final enginePid = (await hello(client))['pid'] as int;
      expect(alive(enginePid), isTrue);
      // A call it is running, which it would finish for up to 5 s more once
      // its input closed.
      final running = client.request('wait', {'ms': 60000, 'n': 0}).result;
      await Future.wait([
        expectLater(running, throwsA(isA<StateError>())),
        expectLater(
          client.request('hello', {}, parse: _exitWorker).result,
          throwsA(isA<StateError>()),
        ),
      ]);
      await client.exited;
      final ended = Stopwatch()..start();
      while (alive(enginePid) && ended.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(alive(enginePid), isFalse, reason: 'java is still running');
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
