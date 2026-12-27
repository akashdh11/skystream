import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show CrashKind, CrashRecord, DeviceFacts, LogEntry, LogLevel, LogRing;
import 'package:skystream/common/diagnostics/app_report.dart';
import 'package:skystream/common/diagnostics/log_tail.dart'
    show LoggedEntry, logEntriesIn;
import 'package:skystream/core/logger/app_logger.dart' show createAppTalker;

final DateTime _now = DateTime.utc(2026, 12, 22, 21, 5);

final ReportHead _head = ReportHead(
  app: 'SkyStream Preview 3.0.0 +50',
  system: 'Android 12',
  device: const DeviceFacts(
    isTv: true,
    isDesktopOs: false,
    osLowRamFlag: false,
    is32BitUserland: true,
    totalRamMb: 1900,
  ),
  written: _now,
);

CrashRecord _crash(int minutes, {String? stack, String message = 'ANR'}) =>
    CrashRecord(
      time: _now.subtract(Duration(minutes: minutes)),
      kind: CrashKind.exit,
      message: message,
      stack: stack,
      context: 'the last run',
    );

/// The newest first, as the log is read back.
List<LoggedEntry> _log(int count, {String Function(int)? say}) => [
  for (var i = count - 1; i >= 0; i--)
    LoggedEntry(
      time: _now.subtract(Duration(seconds: count - i)),
      level: i.isEven ? LogLevel.info : LogLevel.error,
      text: say?.call(i) ?? 'entry $i\n  #0 f$i',
    ),
];

void main() {
  test('says who the app is, how it crashed, and the log as it was written', () {
    final report = appReport(
      head: _head,
      crashes: [_crash(3, stack: '#0      f (package:a/b.dart:1:2)\n')],
      log: _log(2),
    );
    expect(
      report,
      'SkyStream Preview 3.0.0 +50\n'
      'Android 12\n'
      'TV, 1900 MB of memory (${_head.device.ramClass.name}), 32 bit\n'
      'Written 2026-12-22T21:05:00Z. Titles, sites and folder names may be in '
      'it; sign-ins, keys and the rest of an address are not.\n'
      '\n'
      'Crashes\n'
      '2026-12-22T21:02:00Z exit: ANR\n'
      '  in the last run\n'
      '  #0      f (package:a/b.dart:1:2)\n'
      '\n'
      'Log\n'
      '2026-12-22T21:04:58.000Z I entry 0\n'
      '  #0 f0\n'
      '2026-12-22T21:04:59.000Z E entry 1\n'
      '  #0 f1\n',
    );
  });

  test('names what did not come over from version 2, and only then', () {
    final report = appReport(
      head: ReportHead(
        app: _head.app,
        system: _head.system,
        device: _head.device,
        written: _now,
        missing: const ['watch history', 'downloads'],
      ),
      crashes: const [],
      log: const [],
    );
    expect(
      report,
      contains('\nNot taken over from version 2: watch history, downloads\n'),
    );
    expect(
      appReport(head: _head, crashes: const [], log: const []),
      isNot(contains('Not taken over')),
    );
  });

  test('says so when there was no crash and no line', () {
    final report = appReport(head: _head, crashes: const [], log: const []);
    expect(report, endsWith('\nCrashes\nnone\n\nLog\nempty\n'));
  });

  test('tells of the newest ten crashes, and how many more there are', () {
    final report = appReport(
      head: _head,
      crashes: [for (var i = 0; i < 12; i++) _crash(i, message: 'end $i')],
      log: const [],
    );
    expect(report, contains('exit: end 9\n'));
    expect(report, isNot(contains('end 10')));
    expect(report, contains('… and 2 older\n'));
  });

  test('cleans what a crash quotes', () {
    final report = appReport(
      head: _head,
      crashes: [
        _crash(
          1,
          message: 'no answer from https://cdn.example.com/a/b/c?t=abcdefgh',
          stack:
              'java.io.IOException: https://cdn.example.com/d/e?t=ijklmnop\n'
              '\tat a.b.C.d(C.kt:12)',
        ),
      ],
      log: const [],
    );
    expect(report, isNot(contains('abcdefgh')));
    expect(report, isNot(contains('ijklmnop')));
    expect(report, contains('cdn.example.com'));
    expect(report, contains('at a.b.C.d(C.kt:12)'));
  });

  test('a torrent server that did not start is told without the person: in the '
      'log, and in the report', () {
    // The lines of torrent_service.dart, with what the server and the system
    // say in them. The names are made up.
    const query =
        r"powershell.exe -NoProfile -Command Get-Process -Name 'TorrServer' | "
        r"Where-Object { $_.Path -eq 'C:\Users\Ann Example\AppData\Roaming\app"
        r"\TorrServer.exe' } | ForEach-Object { $_.Id }";
    const said = [
      '[Torrent] no server: Exception: Exception: TorrServer did not start: '
          r'open C:\Users\Ann Example\AppData\Roaming\app\config.db: in use. '
          'The old ones could not be listed: ProcessException: Access denied\n'
          '  Command: $query',
      '[Torrent] no server: Exception: TorrServer did not start: open '
          '/home/annexample/.local/share/app/config.db: permission denied',
      '[Torrent] no server: Exception: TorrServer did not start: open '
          '/Users/annexample/Library/Application Support/app/config.db: denied',
    ];
    final ring = LogRing();
    final logger = createAppTalker(releaseMode: true, ring: ring);
    said.forEach(logger.warning);
    final written = [for (final entry in ring.snapshot()) '${entry.format()}\n']
        .join();
    // An older version's log, too, which nobody cleaned on its way in.
    final raw = [
      for (final message in said)
        LogEntry(time: _now, level: LogLevel.warning, message: message),
    ].map((entry) => '${entry.format()}\n').join();

    for (final text in [
      written,
      for (final log in [written, raw])
        appReport(head: _head, crashes: const [], log: logEntriesIn(log)),
    ]) {
      expect(text.toLowerCase(), isNot(contains('example')));
      expect(text.toLowerCase(), isNot(contains(RegExp(r'\bann'))));
      // Why is what a reader needs.
      expect(text, contains(r'open ~\AppData\Roaming\app\config.db: in use'));
      expect(text, contains(r"-eq '~\AppData\Roaming\app\TorrServer.exe'"));
      expect(text, contains('open ~/.local/share/app/config.db: permission'));
      expect(text, contains('open ~/Library/Application Support/app/config'));
    }
  });

  test('for the clipboard it is cut between two entries, the oldest first', () {
    for (final count in [10, 5000]) {
      for (final crashes in [1, 10]) {
        final report = appReport(
          head: _head,
          crashes: [
            for (var i = 0; i < crashes; i++)
              _crash(i, stack: 'at a.b.C.d(C.kt:12)\n' * 400),
          ],
          log: _log(count),
          most: kCopiedReportChars,
        );
        expect(report.length, lessThanOrEqualTo(kCopiedReportChars));
        expect(report, endsWith('E entry ${count - 1}\n  #0 f${count - 1}\n'));
        final log = report.split('\nLog\n')[1].split('\n');
        final told = RegExp(r'^… (\d+) older entries left out$')
            .firstMatch(log.first);
        final entries = 'entry '.allMatches(report.split('\nLog\n')[1]).length;
        expect(entries + int.parse(told?[1] ?? '0'), count);
        if (told != null) expect(log[1], contains(' entry '));
        expect(told == null, count == 10);
      }
    }
  });

  test('an entry longer than the room is left out with those before it', () {
    final report = appReport(
      head: _head,
      crashes: const [],
      log: _log(3, say: (i) => i == 1 ? 'x' * 2000 : 'entry $i'),
      most: 1000,
    );
    expect(report, contains('entry 2'));
    expect(report, isNot(contains('entry 0')));
    expect(report, contains('… 2 older entries left out\n'));
  });
}
