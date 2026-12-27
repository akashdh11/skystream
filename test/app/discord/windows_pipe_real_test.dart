// The line to Discord over a real pipe of Windows: PowerShell opens one of its own
// name and speaks as Discord does.
@TestOn('windows')
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/discord/discord_places.dart';

/// It answers a hello, asks "are you there?" twice, answers each message, and then
/// says what it heard: a line for each frame. After a frame that takes the film away
/// it goes when it is to ([goesFirst]), or waits until the app has gone. The app may go
/// in the middle of an answer: what it said before is still heard. Its pipe has room for
/// 64 KB each way, as one of Node's has. PowerShell's own has none: it takes no more of a
/// frame than is being read at the moment, and the app doesn't wait for the rest.
String _standIn(String name, {required bool goesFirst}) =>
    '''
\$ErrorActionPreference = 'Stop'
\$pipe = New-Object System.IO.Pipes.NamedPipeServerStream '$name', InOut, 1, Byte, Asynchronous, 65536, 65536
[Console]::Out.WriteLine('open')
\$pipe.WaitForConnection()
function Get-Bytes(\$count) {
  \$bytes = New-Object byte[] \$count
  \$at = 0
  while (\$at -lt \$count) {
    try { \$n = \$pipe.Read(\$bytes, \$at, \$count - \$at) } catch { return \$null }
    if (\$n -eq 0) { return \$null }
    \$at += \$n
  }
  , \$bytes
}
function Send-Frame(\$kind, \$text) {
  \$body = [Text.Encoding]::UTF8.GetBytes(\$text)
  \$frame = [BitConverter]::GetBytes([int]\$kind) + [BitConverter]::GetBytes([int]\$body.Length) + \$body
  try {
    \$pipe.Write(\$frame, 0, \$frame.Length)
    \$pipe.Flush()
  } catch { }
}
while (\$true) {
  \$head = Get-Bytes 8
  if (\$null -eq \$head) { [Console]::Out.WriteLine('left'); break }
  \$kind = [BitConverter]::ToInt32(\$head, 0)
  \$body = Get-Bytes ([BitConverter]::ToInt32(\$head, 4))
  if (\$kind -eq 0) {
    Send-Frame 1 '{"cmd":"DISPATCH","evt":"READY","data":{"v":1}}'
    Send-Frame 3 '{"n":1}'
    Send-Frame 3 '{"n":2}'
  }
  if (\$kind -eq 1) { Send-Frame 1 '{"cmd":"SET_ACTIVITY"}' }
  [Console]::Out.WriteLine("\$kind " + [Convert]::ToBase64String(\$body))
  if (\$kind -eq 1) {
    \$text = [Text.Encoding]::UTF8.GetString(\$body)
    if (${goesFirst ? r'$true' : r'$false'} -and -not \$text.Contains('activity')) { break }
  }
}
\$pipe.Dispose()
''';

Future<(StreamIterator<String>, String)> _open({
  required bool goesFirst,
}) async {
  final name = 'skystream-test-$pid-${goesFirst ? 1 : 0}';
  final folder = Directory.systemTemp.createTempSync('discord');
  final script = File('${folder.path}\\stand-in.ps1')
    ..writeAsStringSync(_standIn(name, goesFirst: goesFirst));
  final process = await Process.start('powershell', [
    ...['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script.path],
  ]);
  process.stderr.transform(utf8.decoder).listen(printOnFailure);
  addTearDown(() async {
    process.kill();
    await process.exitCode;
    folder.deleteSync(recursive: true);
  });
  final lines = StreamIterator(
    process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
  );
  await lines.moveNext();
  expect(lines.current, 'open');
  return (lines, '\\\\.\\pipe\\$name');
}

void main() {
  /// The next frame that isn't an answer to "are you there?".
  Future<(int, Object?)> next(StreamIterator<String> heard) async {
    while (await heard.moveNext()) {
      final [kind, body] = heard.current.split(' ');
      if (kind == '4') continue;
      return (int.parse(kind), jsonDecode(utf8.decode(base64Decode(body))));
    }
    fail('it has gone');
  }

  test('nobody listens there', () async {
    expect(
      await openDiscordLine('42', places: [r'\\.\pipe\skystream-test-none']),
      isNull,
    );
  });

  test('a film is shown and taken away, and the app goes', () async {
    final (heard, place) = await _open(goesFirst: false);
    final line = (await openDiscordLine('42', places: [place]))!;
    final (hello, who) = await next(heard);
    expect(hello, 0);
    expect(who, {'v': 1, 'client_id': '42'});

    // While it stands idle it answers, and a later word still goes.
    await Future<void>.delayed(const Duration(seconds: 1));
    final title = 'ಹಾರ್ಬರ್ ' * 200;
    line.show({'details': title});
    final (kind, body) = await next(heard);
    expect(kind, 1);
    expect(body, {
      'cmd': 'SET_ACTIVITY',
      'nonce': '1',
      'args': {
        'pid': pid,
        'activity': {'details': title},
      },
    });

    line
      ..show(null)
      ..close();
    expect((await next(heard)).$1, 1);
    expect(await heard.moveNext(), isTrue);
    expect(heard.current, 'left');
  });

  test('Discord is quit', () async {
    final (_, place) = await _open(goesFirst: true);
    final line = (await openDiscordLine('42', places: [place]))!;
    line.show(null);
    await line.over.timeout(const Duration(seconds: 10));
    line
      ..show(null)
      ..close();
  });
}
