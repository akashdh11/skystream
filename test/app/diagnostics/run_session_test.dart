/// In which boot and which login the app runs (plan 6F, R17): what tells two of
/// them apart, and what each system says. The marker that keeps it is
/// unclean_exit_marker_test.dart's.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/diagnostics/exit_reason_reader.dart'
    show diagnosticsChannel;
import 'package:skystream/app/diagnostics/run_session.dart';
import 'package:skystream/app/diagnostics/run_session_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final noon = DateTime.utc(2026, 12, 22, 12);

  group('two runs', () {
    test('are in the same session unless something both know differs', () {
      const here = RunSession(boot: 'a', login: '3');
      expect(here.canBe(const RunSession(boot: 'a', login: '3')), isTrue);
      expect(here.canBe(const RunSession(boot: 'b', login: '3')), isFalse);
      expect(here.canBe(const RunSession(boot: 'a', login: '4')), isFalse);
      expect(here.canBe(const RunSession(boot: 'a')), isTrue);
      expect(here.canBe(const RunSession(login: '3')), isTrue);
      expect(here.canBe(const RunSession()), isTrue);
      const newer = RunSession(boot: 'a', installation: '2');
      expect(newer.canBe(const RunSession(boot: 'a')), isTrue);
      expect(
        newer.canBe(const RunSession(boot: 'a', installation: '1')),
        isFalse,
        reason: 'the app was updated in the same boot',
      );
    });
    test('that know only the time of their boot may be a minute apart, in '
        'either direction', () {
      final here = RunSession(bootedAt: noon);
      RunSession later(int seconds) =>
          RunSession(bootedAt: noon.add(Duration(seconds: seconds)));
      expect(here.canBe(later(60)), isTrue);
      expect(here.canBe(later(-60)), isTrue);
      expect(here.canBe(later(61)), isFalse);
      expect(here.canBe(later(-61)), isFalse);
    });
    test('the login counts where the boot is the same: Windows shuts down '
        'without ending it', () {
      final here = RunSession(bootedAt: noon, login: '3e7a1');
      expect(here.canBe(RunSession(bootedAt: noon, login: '51c02')), isFalse);
    });
  });

  test('it goes through a line of text, and what is none gives none', () {
    for (final session in [
      const RunSession(boot: 'a', login: '3', installation: '9'),
      RunSession(bootedAt: noon),
      const RunSession(),
    ]) {
      final line = session.encode();
      expect(line, isNot(contains('\n')));
      final read = RunSession.parse(line)!;
      expect(
        (read.boot, read.bootedAt, read.login, read.installation),
        (session.boot, session.bootedAt, session.login, session.installation),
      );
    }
    for (final other in ['', 'x', '[1]', '"a"', '{"boot":1']) {
      expect(RunSession.parse(other), isNull, reason: other);
    }
    expect(RunSession.parse('{"boot":1,"bootedAt":"x"}')!.boot, isNull);
  });

  group('Linux', () {
    Future<RunSession?> read(
      Map<String, String> files, [
      Map<String, String> environment = const {},
    ]) => readRunSession(
      platform: TargetPlatform.linux,
      environment: environment,
      read: (path) async =>
          files[path] ?? (throw PathNotFoundException(path, const OSError())),
    );
    const boot = '/proc/sys/kernel/random/boot_id';
    const login = '/proc/self/sessionid';

    test(
      'gives the kernel\'s id of the boot and its number of the login',
      () async {
        final session = await read(
          {boot: 'f00d\n', login: '3'},
          {'XDG_SESSION_ID': 'c2'},
        );
        expect((session!.boot, session.login), ('f00d', '3'));
      },
    );
    test('falls back on the session manager\'s, and on neither', () async {
      expect(
        (await read(
          {boot: 'f00d', login: '4294967295'},
          {'XDG_SESSION_ID': 'c2'},
        ))!.login,
        'c2',
      );
      final bare = await read({});
      expect((bare!.boot, bare.login), (null, null));
    });
  });

  group('Android', () {
    void answer(Future<Object?>? Function(MethodCall call)? how) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(diagnosticsChannel, how);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(diagnosticsChannel, null),
      );
    }

    Future<RunSession?> read() =>
        readRunSession(platform: TargetPlatform.android);

    test('gives how often it was started, and when the app was installed '
        'last', () async {
      final calls = <String>[];
      Map<String, Object?> says = {'boot': 12, 'installed': 1766448000000};
      answer((call) async {
        calls.add(call.method);
        return says;
      });
      final session = (await read())!;
      expect((session.boot, session.installation), ('12', '1766448000000'));
      expect(calls, ['runSession']);
      says = {'boot': null, 'installed': 1766448000000};
      expect((await read())!.boot, isNull);
    });
    test('and nothing when it doesn\'t say, or fails', () async {
      answer((_) async => null);
      expect(await read(), isNull);
      answer((_) async => throw PlatformException(code: 'x'));
      expect(await read(), isNull);
      answer(null);
      expect(await read(), isNull);
    });
  });

  test('macOS gives the kernel\'s id of the boot', () async {
    final session = await readRunSession(platform: TargetPlatform.macOS);
    final said = Process.runSync('sysctl', ['-n', 'kern.bootsessionuuid']);
    expect(session!.boot, (said.stdout as String).trim());
    expect(session.boot, isNotEmpty);
    expect(session.login, isNull);
  }, testOn: 'mac-os');

  test('Linux gives both on a real one', () async {
    final session = await readRunSession(platform: TargetPlatform.linux);
    expect(session!.boot, hasLength(36));
  }, testOn: 'linux');

  test(
    'Windows gives the login and the time of the boot, the same twice',
    () async {
      final session = await readRunSession(platform: TargetPlatform.windows);
      expect(session!.login, isNotEmpty);
      expect(session.bootedAt!.isBefore(DateTime.now()), isTrue);
      final again = await readRunSession(platform: TargetPlatform.windows);
      expect(session.canBe(again!), isTrue);
      expect(again.login, session.login);
    },
    testOn: 'windows',
  );
}
