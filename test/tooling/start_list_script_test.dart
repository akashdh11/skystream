// tool/perf/start_list.sh, which records what the Android app's start uses and says when that list is old. `check` runs
// in a small git repository of its own; `record` runs against a fake device on the shared script rig
// (test/tooling/support/script_rig.dart), whose fake `adb` and `flutter` log every call. What is pinned is what the
// script said, wrote and did.
@TestOn('!windows')
@Timeout(Duration(minutes: 1))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/script_rig.dart';

const _script = 'tool/perf/start_list.sh';
const _list = 'android/app/src/main/baselineProfiles/startup-prof.txt';
const _pkg = 'dev.akash.skystream.preview';
const _ours =
    'packages/cs3_engine/android/src/main/kotlin/dev/akash/cs3engine/android/WindowHook.kt';
const _notNamed =
    'packages/cs3_engine/android/src/main/kotlin/dev/akash/cs3engine/android/Dialogs.kt';

void main() {
  late ScriptRig rig;

  File file(String path) => File('${rig.root.path}/$path');

  void write(String path, String text) => file(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  void git(List<String> words) {
    final run = Process.runSync('git', [
      for (final set in ['user.name=T', 'user.email=t@example.com']) ...[
        '-c',
        set,
      ],
      '-c',
      'commit.gpgsign=false',
      ...words,
    ], workingDirectory: rig.root.path);
    expect(run.exitCode, 0, reason: '${run.stderr}');
  }

  void commit(String what) {
    git(['add', '-A', '.']);
    git(['commit', '-q', '-m', what]);
  }

  setUp(() async {
    rig = await ScriptRig.create();
    for (final path in [_script, 'tool/perf/lib.sh']) {
      write(path, File(path).readAsStringSync());
      Process.runSync('chmod', ['755', file(path).path]);
    }
    write('.gitignore', '.rig\nbin\n');
  });

  Future<(int, String)> run(
    List<String> words, [
    Map<String, String>? env,
  ]) async {
    final run = await rig.run([_script, ...words], env: env ?? const {});
    final code = await run.exitCode;
    return (code, run.stderr);
  }

  group('check', () {
    setUp(() {
      write('pubspec.lock', 'one');
      write(_ours, 'class WindowHook');
      write(_notNamed, 'class Dialogs');
      git(['init', '-q']);
      write(
        _list,
        'Ldev/akash/cs3engine/android/WindowHook;\n'
        r'HSPLdev/akash/cs3engine/android/WindowHook$on$1;->run()V'
        '\nPLandroidx/activity/ComponentActivity;-><init>()V\n',
      );
      commit('Record the start');
    });

    test('a list with nothing newer is as new as the start', () async {
      write(_notNamed, 'class Dialogs2');
      write('lib/main.dart', 'main() {}');
      commit('Something the start does not use');
      final (code, said) = await run(['check']);
      expect(said, contains('as new as the start'));
      expect(code, 0);
    });

    for (final (what, path) in [
      ('a file whose class the list names', _ours),
      ('the versions', 'pubspec.lock'),
      ("the app's own code", 'android/app/src/main/kotlin/MainActivity.kt'),
      ('the Gradle file', 'android/app/build.gradle.kts'),
    ]) {
      test('a list older than $what is old, and names the commit', () async {
        write(path, 'two');
        commit('Change the start');
        final (code, said) = await run(['check']);
        expect(said, contains('older than the start'));
        expect(said, contains('Change the start'));
        expect(code, 1);
      });
    }

    test('a list that is not committed yet is not judged', () async {
      write(_list, 'Ldev/akash/cs3engine/android/WindowHook;\n');
      final (code, said) = await run(['check']);
      expect(said, contains('not committed yet'));
      expect(code, 1);
    });
  });

  group('record', () {
    const env = {'START_LIST_SETTLE_S': '1', 'START_LIST_LEAST': '2'};
    const recorded =
        'PLb/a;->c()V\r\n'
        'HSPLdev/akash/skystream/MainActivity;->onCreate(Landroid/os/Bundle;)V\r\n'
        'PLandroidx/profileinstaller/ProfileVerifier;->a()V\r\n'
        'HSPLa;->e(ILjava/lang/String;)V\r\n'
        'Landroidx/activity/ComponentActivity;\r\n';

    void device(String profile) {
      rig
        ..fakeCommand('sleep', const [
          FakeCall(['*']),
        ])
        ..fakeCommand('flutter', const [
          FakeCall(['build', 'apk', '*']),
        ])
        ..fakeCommand('adb', [
          const FakeCall([
            '-s',
            '*',
            'devices',
          ], stdout: 'List of devices attached\nfake-1\tdevice\n\n'),
          const FakeCall(['-s', '*', 'install', '*'], stdout: 'Success\n'),
          const FakeCall([
            '-s',
            '*',
            'shell',
            'pm',
            'clear',
            _pkg,
          ], stdout: 'Success\r\n'),
          const FakeCall([
            '-s',
            '*',
            'shell',
            'am',
            'start',
            '*',
          ], stdout: 'Starting\r\nStatus: ok\r\n'),
          const FakeCall(['-s', '*', 'shell', 'am', 'force-stop', _pkg]),
          const FakeCall(['-s', '*', 'shell', 'am', 'broadcast', '*']),
          const FakeCall(['-s', '*', 'shell', 'cmd', 'package', '*']),
          FakeCall(const ['-s', '*', 'shell', '*'], stdout: profile),
        ]);
    }

    test('writes what a build knows by its name, sorted', () async {
      device(recorded);
      final (code, said) = await run(['record', '--serial', 'fake-1'], env);
      expect(code, 0, reason: said);
      expect(file(_list).readAsLinesSync(), [
        'HSPLdev/akash/skystream/MainActivity;->onCreate(Landroid/os/Bundle;)V',
        'Landroidx/activity/ComponentActivity;',
        'PLb/a;->c()V',
      ]);
      final calls = [
        for (final call in rig.log)
          if (call.name == 'adb') call.words,
      ];
      expect(calls.every((words) => words[1] == 'fake-1'), isTrue);
      expect(calls.where((words) => words.contains('start')), hasLength(2));
      expect(calls.last, ['-s', 'fake-1', 'shell', 'pm', 'clear', _pkg]);
    });

    test('a device that names next to nothing changes no list', () async {
      write(_list, 'the old one\n');
      device('Landroidx/activity/ComponentActivity;\r\n');
      final (code, said) = await run(['record', '--serial', 'fake-1'], env);
      expect(code, 1);
      expect(said, contains('stays as it was'));
      expect(file(_list).readAsStringSync(), 'the old one\n');
    });

    test('it picks no device itself', () async {
      device(recorded);
      final (code, _) = await run(['record'], env);
      expect(code, 2);
      expect(rig.log, isEmpty);
    });
  });
}
