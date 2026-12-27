/// What Windows' installer does to the folder of a version before it, and to
/// Windows' firewall.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The lines of the section [name] in [iss], without comments and empty ones.
List<String> _section(String iss, String name) {
  final lines = iss.split('\n').map((line) => line.trimRight()).toList();
  final start = lines.indexOf('[$name]');
  if (start < 0) return const [];
  return [
    for (final line
        in lines
            .skip(start + 1)
            .takeWhile((line) => !RegExp(r'^\[\w+\]$').hasMatch(line)))
      if (line.isNotEmpty && !line.startsWith(';')) line,
  ];
}

void main() {
  final iss = File('windows/packaging/exe/setup.iss').readAsStringSync();
  final deletes = [
    for (final line in _section(iss, 'InstallDelete'))
      RegExp(r'^Type: (\w+); Name: "\{app\}\\([^"\\*?]+)"; Check: (\w+)$')
          .firstMatch(line)
          ?.groups([1, 2, 3])
          .join(' '),
  ];

  test('an update takes away all that 2.8 and 2.9 played with', () {
    // Each DLL in the root of libVLC 3.0.23 and 3.0.24 for Windows, the program
    // that wrote its plugins' list, the five folders and the app's own plugin.
    expect(deletes, [
      'files libvlc.dll HasOldPlayer',
      'files libvlccore.dll HasOldPlayer',
      'files axvlc.dll HasOldPlayer',
      'files npvlc.dll HasOldPlayer',
      'files vlc-cache-gen.exe HasOldPlayer',
      'filesandordirs hrtfs HasOldPlayer',
      'filesandordirs locale HasOldPlayer',
      'filesandordirs lua HasOldPlayer',
      'filesandordirs plugins HasOldPlayer',
      'filesandordirs skins HasOldPlayer',
      // Last, for the others ask for it.
      'files vlc_player_plugin.dll IsRestOfOldPlayerGone',
    ]);
  });

  // `vlc-cache-gen.exe` may still run from 2.9's own installer and hold files in
  // `plugins`. Without the mark no later update would look for what stayed.
  test('the mark stays as long as anything else of theirs does', () {
    final body = RegExp(
      r'function IsRestOfOldPlayerGone: Boolean;\s+begin\s+Result := '
      r"((?:IsGone\('[^']+'\)(?:\s+and\s+)?)+);\s+end;",
    ).firstMatch(iss)?.group(1);
    expect(
      RegExp(r"IsGone\('([^']+)'\)")
          .allMatches(body ?? '')
          .map((it) => it.group(1)),
      [
        for (final line in deletes.take(deletes.length - 1))
          line!.split(' ')[1],
      ],
    );
  });

  // A person may install into a folder that holds a `plugins` of another
  // program.
  test('nothing goes where neither of them is installed', () {
    expect(
      iss.replaceAll('\r\n', '\n'),
      contains(
        'function HasOldPlayer: Boolean;\n'
        'begin\n'
        "  Result := FileExists(ExpandConstant('{app}\\vlc_player_plugin.dll'));\n"
        'end;\n',
      ),
    );
  });

  // Windows asks about an app that listens, and "Cancel" there shuts the phone
  // out for good. Setup's rule saves the question, for whoever wants it.
  group("the phone remote's rule", () {
    const netsh =
        r'Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall ';
    const remove =
        '${netsh}delete rule name=""{#RemoteRule}"""; Flags: runhidden';
    final run = _section(iss, 'Run');

    test('is a ticked task that says what it does', () {
      final task = _section(
        iss,
        'Tasks',
      ).singleWhere((line) => line.startsWith('Name: "phoneremote"'));
      expect(
        task,
        contains(
          'Description: "Let phones on your home network control {#AppName} '
          '(Windows Firewall)"',
        ),
      );
      expect(task, isNot(contains('Flags:')));
      // Else an update would tick again what a person has unticked.
      expect(iss, isNot(contains('UsePreviousTasks')));
    });

    test('lets in the app alone, over TCP, from its own private network', () {
      expect(
        run[1],
        '${netsh}add rule name=""{#RemoteRule}"" dir=in action=allow '
        r'program=""{app}\skystream.exe"" protocol=TCP profile=private '
        'remoteip=localsubnet"; Flags: runhidden; Tasks: phoneremote',
      );
    });

    test('is there once at most, and goes with the app', () {
      expect(run.first, remove);
      expect(_section(iss, 'UninstallRun'), [
        '$remove; RunOnceId: "PhoneRemoteRule"',
      ]);
      expect('netsh.exe'.allMatches(iss), hasLength(3));
    });

    // Windows names the rules that it writes itself after the app. Those are
    // the person's answer.
    test("has a name of its own, and the preview's another", () {
      expect(iss, contains('#define RemoteRule AppName + " phone remote"'));
      expect(
        RegExp('#define AppName "(.+)"').allMatches(iss).map((it) => it[1]),
        ['SkyStream Preview', 'SkyStream'],
      );
    });
  });
}
