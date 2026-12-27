/// The downloads of the real app on the computer that this runs on: Windows,
/// Linux or macOS (plan 5B, section 8, and the end of Phase 5).
///
/// It builds the app with its remote control
/// (`integration_test/library/downloads_remote.dart`), serves it films and small
/// streams from this computer, and ends each step with the same question: is
/// the file the film, to the byte? What `downloads_round.py` does with a device
/// from outside, this does with a program of its own, which it starts and kills.
///
/// ```sh
/// flutter test --no-pub tool/library/desktop_round_test.dart
/// ```
///
/// It needs a screen, and an app without downloads. `ROUND_APP` names a program
/// that is built already, `ROUND_SITE` and `ROUND_REMOTE` other ports, and
/// `ROUND_SMALL` a folder on a small disk, 100 to 300 MB, to be filled: a disk
/// image, a stick, or such a disk of another computer that is shared with this
/// one. Linux has one of its own. Nothing leaves this computer, and nothing
/// stays but the build: the films go to a folder of their own.
///
/// Each step prints one line, `ROUND …`.
// The lines are its result.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/testing.dart' show SmallStream;

import '../../packages/sky_downloads/tool/film_site.dart' as film_site;

/// The ports of the site and of the app's remote control. Two rounds at once on
/// one computer take two pairs.
final int _site = _port('ROUND_SITE') ?? 18487;
final int _remote = _port('ROUND_REMOTE') ?? 18491;

int? _port(String name) => int.tryParse(Platform.environment[name] ?? '');

/// The streams that the site has, by the name of their folder.
final Map<String, SmallStream> _streams = {
  'small-ts': SmallStream(count: 40, hasSoundApart: true, breaksAt: {20}),
  'small-mp4': SmallStream(count: 40, isMp4: true, hasSoundApart: true),
};

void main() {
  late final Directory place;
  late final _App app;
  final round = _Round();

  setUpAll(() async {
    place = Directory(
      (await Directory.systemTemp.createTemp('skystream round '))
          .resolveSymbolicLinksSync(),
    );
    for (final MapEntry(key: name, value: stream) in _streams.entries) {
      _write(stream, Directory(p.join(place.path, 'site', name)));
    }
    unawaited(film_site.main(['$_site', p.join(place.path, 'site')]));
    app = _App(Platform.environment['ROUND_APP'] ?? await _build());
    await round.open(app);
    // One with a blank and one that isn't Latin, as somebody's own can be.
    await round.folder(p.join(place.path, 'Filme und Serien', 'फ़िल्में'));
  });

  tearDownAll(() async {
    try {
      await round.end();
    } finally {
      await app.kill();
      await place.delete(recursive: true);
    }
  });

  void step(String name, Future<String> Function() run) => test(name, () async {
    final took = Stopwatch()..start();
    final said = await run();
    print('ROUND $name: $said (${took.elapsed.inSeconds} s)');
  }, timeout: const Timeout(Duration(minutes: 10)));

  step('six at once: three run, and all are whole', () async {
    await round.site('kbps=40000');
    final films = [for (var k = 0; k < 6; k++) await round.start(20)];
    for (final film in films) {
      await round.whole(film, 20);
    }
    final log = [
      for (final line in await round.log())
        if (films.contains(line['i'])) line,
    ];
    // A line counts as open until its socket is closed, a moment after its film
    // is whole.
    final most = [
      for (final line in log)
        log
            .where(
              (it) =>
                  (it['at']! as int) <= (line['at']! as int) &&
                  (line['at']! as int) < (it['over'] as int? ?? 1 << 60) - 250,
            )
            .length,
    ].reduce((a, b) => a > b ? a : b);
    expect(most, lessThanOrEqualTo(3));
    return 'right, $most at once';
  });

  step('killed without a word, and opened again', () async {
    await round.site('kbps=16000');
    final runs = await round.start(40), paused = await round.start(40);
    await round.untilSent(runs, 10);
    await round.untilSent(paused, 10);
    await round.order(paused, 'pause');
    await app.kill();
    await round.site('kbps=0');
    await round.open(app);
    final said = await round.whole(runs, 40);
    expect((await round.row(paused))?['phase'], 'paused');
    await round.order(paused, 'resume');
    return '$said; the paused one: ${await round.whole(paused, 40)}';
  });

  step('the link dies half-way, and Retry finds it alive', () async {
    await round.site('kbps=16000');
    final film = await round.start(40);
    await round.untilSent(film, 15);
    await round.site('i=$film&how=gone');
    final row = await round.untilPhase(film, {'failed'});
    expect(row['problem'], 'linkExpired');
    expect(row['received'], greaterThan(0));
    await round.site('i=$film&how=plain');
    await round.site('kbps=0');
    await round.order(film, 'retry');
    return round.whole(film, 40);
  });

  step('the line is cut five times', () async {
    await round.site('kbps=30000');
    final film = await round.start(60);
    for (final mb in [8, 16, 24, 32, 40]) {
      await round.untilSent(film, mb);
      await round.site('i=$film&how=cut');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await round.site('i=$film&how=plain');
    }
    return round.whole(film, 60);
  });

  step('a site that sends no stretches, and a kill', () async {
    await round.site('i=*&how=noranges');
    await round.site('kbps=16000');
    final film = await round.start(20);
    await round.untilSent(film, 8);
    await app.kill();
    await round.site('kbps=0');
    await round.open(app);
    final said = await round.whole(film, 20);
    await round.site('i=*&how=plain');
    return said;
  });

  for (final name in _streams.keys) {
    step('the stream $name, joined to one file', () async {
      await round.site('kbps=0');
      final right = _streams[name]!.joined;
      final film = await round.startStream(name);
      final row = await round.untilPhase(film, {'done', 'failed'});
      expect(row['phase'], 'done', reason: '$row');
      final got = await round.ask('/sum?i=$film') as Map<String, Object?>;
      expect(got['length'], right.length);
      expect(got['sha256'], '${sha256.convert(right)}');
      return '${right.length} bytes, right';
    });
  }

  step('the computer is held awake while it loads, and no longer', () async {
    final before = await app.isHeldAwake();
    await round.site('kbps=8000');
    final film = await round.start(20);
    await round.untilSent(film, 4);
    final during = await app.isHeldAwake();
    final said = app.saidOfAwake;
    await round.site('kbps=0');
    await round.whole(film, 20);
    await Future<void>.delayed(const Duration(seconds: 5));
    final after = await app.isHeldAwake();
    // Windows tells of the whole computer, and somebody else can hold it too.
    if (before == false) {
      expect(during, isTrue, reason: 'while it loads the system says: $said');
      expect(after, isFalse, reason: 'then it says: ${app.saidOfAwake}');
    }
    return 'before $before, while it loads $during, after $after';
  });

  step('the disk is full, and has room again', () async {
    final disk =
        Platform.environment['ROUND_SMALL'] ??
        (Platform.isLinux ? Platform.environment['XDG_RUNTIME_DIR'] : null);
    if (disk == null) return 'not here: ROUND_SMALL names no small disk';
    final small = await Directory(disk).createTemp('skystream-round-');
    try {
      return await _onSmallDisk(round, small);
    } finally {
      await round.folder(p.join(place.path, 'Filme und Serien', 'फ़िल्में'));
      await small.delete(recursive: true);
    }
  });
}

/// At most this much is written to fill the small disk: a large one, named by
/// mistake, stays as it is.
const _fillAtMost = 2048;

Future<String> _onSmallDisk(_Round round, Directory small) async {
  await round.folder(small.path);
  await round.site('kbps=8000');
  final film = await round.start(60);
  await round.untilSent(film, 5);
  final fill = File(p.join(small.path, 'fill'));
  final open = await fill.open(mode: FileMode.append);
  var isFull = false;
  try {
    final mb = List.filled(1 << 20, 1);
    for (var k = 0; k < _fillAtMost; k++) {
      await open.writeFrom(mb);
      await open.flush();
    }
  } on FileSystemException {
    isFull = true;
  }
  try {
    await open.close();
  } on FileSystemException {
    // What it still held doesn't fit either.
  }
  if (!isFull) {
    await fill.delete();
    await round.order(film, 'cancel');
    return 'not here: $_fillAtMost MB went into it';
  }
  final row = await round.untilPhase(film, {'failed'});
  expect(row['problem'], 'noSpace');
  await fill.delete();
  await round.site('kbps=0');
  await round.order(film, 'retry');
  final said = await round.whole(film, 60);
  await round.order(film, 'delete');
  return said;
}

/// Writes [stream] into [folder], as a site has it.
void _write(SmallStream stream, Directory folder) {
  folder.createSync(recursive: true);
  void file(String name, Object what) {
    final file = File(p.join(folder.path, name));
    what is String
        ? file.writeAsStringSync(what)
        : file.writeAsBytesSync(what as List<int>);
  }

  file('main.m3u8', stream.main);
  file('picture.m3u8', stream.list());
  file('sound.m3u8', stream.list(isSound: true));
  file('phead.mp4', stream.head);
  file('ahead.mp4', stream.soundHead);
  for (var k = 0; k < stream.count; k++) {
    file('p$k.${stream.ending}', stream.picture(k));
    file('a$k.${stream.ending}', stream.sound(k));
  }
}

/// Builds the app for this computer, and gives its program.
Future<String> _build() async {
  final (target, folder) = switch (Abi.current()) {
    Abi.linuxArm64 => ('linux', 'build/linux/arm64/debug/bundle'),
    Abi.linuxX64 => ('linux', 'build/linux/x64/debug/bundle'),
    Abi.windowsArm64 => ('windows', 'build/windows/arm64/runner/Debug'),
    Abi.windowsX64 => ('windows', 'build/windows/x64/runner/Debug'),
    Abi.macosArm64 ||
    Abi.macosX64 => ('macos', 'build/macos/Build/Products/Debug-preview'),
    final other => throw UnsupportedError('$other'),
  };
  final built = await Process.run(
    p.join(Platform.environment['FLUTTER_ROOT'] ?? '', 'bin', 'flutter'),
    [
      'build',
      target,
      '--debug',
      '--no-pub',
      if (Platform.isMacOS) ...['--flavor', 'preview'],
      '--dart-define=SKYSTREAM_CHANNEL=preview',
      '--dart-define=DOWNLOADS_REMOTE_PORT=$_remote',
      '--target=integration_test/library/downloads_remote.dart',
    ],
    runInShell: Platform.isWindows,
  );
  if (built.exitCode != 0) {
    fail('It was not built:\n${built.stdout}\n${built.stderr}');
  }
  if (Platform.isMacOS) {
    final bundle = Directory(folder)
        .listSync()
        .firstWhere((it) => it.path.endsWith('.app'));
    return Directory(p.join(bundle.path, 'Contents', 'MacOS'))
        .listSync()
        .single
        .absolute
        .path;
  }
  final name = RegExp(r'set\(BINARY_NAME "([^"]+)"\)')
      .firstMatch(File('$target/CMakeLists.txt').readAsStringSync())![1]!;
  return File(p.join(folder, Platform.isWindows ? '$name.exe' : name))
      .absolute
      .path;
}

/// The program, which this starts and kills.
final class _App {
  _App(this.program);

  final String program;
  Process? _runs;

  /// What the system has said of it, when it was asked last.
  String saidOfAwake = '';

  Future<void> open() async {
    // `flutter test` sets it, and a debug build that has it takes itself for one
    // on Android: nothing of a desktop's own would be tried.
    final runs = _runs = await Process.start(
      program,
      const [],
      environment: {...Platform.environment}..remove('FLUTTER_TEST'),
      includeParentEnvironment: false,
    );
    unawaited(runs.stdout.drain<void>());
    unawaited(runs.stderr.drain<void>());
  }

  /// Without a word, as the system or somebody's impatience does it.
  Future<void> kill() async {
    _runs?.kill(ProcessSignal.sigkill);
    await _runs?.exitCode;
    _runs = null;
  }

  /// Whether the system says that this computer is held awake. Null when it
  /// can't be asked.
  Future<bool?> isHeldAwake() async {
    saidOfAwake = '';
    Future<String> said(String program, List<String> what) async =>
        '${(await Process.run(program, what)).stdout}'.trim();
    if (Platform.isMacOS) {
      final all = await said('pmset', ['-g', 'assertions']);
      final ours = [
        for (final line in all.split('\n'))
          if (line.contains('pid ${_runs?.pid}(') || line.contains('SkyStream'))
            line.trim(),
      ];
      saidOfAwake = '$ours, the app is ${_runs?.pid}';
      return ours.any(
        (it) => it.contains('pid ${_runs?.pid}(') && it.contains('Idle'),
      );
    }
    if (Platform.isWindows) {
      // SystemExecutionState: 1 is ES_SYSTEM_REQUIRED.
      final state = int.tryParse(
        await said('powershell', ['-NoProfile', '-Command', _askWindows]),
      );
      return state == null ? null : state & 1 != 0;
    }
    try {
      // Whoever runs this may hold the session too, so only a hold with the app's
      // own reason counts, in the desktop's list or in logind's.
      Future<String> desktop(String object, String method) => said('gdbus', [
        ...['call', '--session', '--dest', 'org.gnome.SessionManager'],
        ...['--object-path', object, '--method', method],
      ]);
      const manager = '/org/gnome/SessionManager';
      final all = await desktop(
        manager,
        'org.gnome.SessionManager.GetInhibitors',
      );
      final reasons = [
        for (final hold in RegExp('$manager/Inhibitor\\d+').allMatches(all))
          await desktop(
            hold[0]!,
            'org.gnome.SessionManager.Inhibitor.GetReason',
          ),
      ];
      final system = await said('systemd-inhibit', ['--list', '--no-legend']);
      saidOfAwake = 'the desktop: $reasons, logind: $system';
      return [...reasons, system].any((it) => it.contains('Downloading'));
    } on ProcessException {
      return null;
    }
  }

  static const _askWindows = r'''
$call = '[DllImport("powrprof.dll")] public static extern uint CallNtPowerInformation(int level, System.IntPtr into, uint size, out uint state, uint length);'
$power = Add-Type -MemberDefinition $call -Name Power -Namespace Round -PassThru
$state = [uint32]0
[void]$power::CallNtPowerInformation(16, [System.IntPtr]::Zero, 0, [ref]$state, 4)
$state
''';
}

/// The site's and the app's remote controls, and what the steps are made of.
final class _Round {
  int _number = 0;
  int _first = 1;

  Future<Object?> _get(int port, String path) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port$path'),
      );
      final body = await (await request.close()).transform(utf8.decoder).join();
      return body.isEmpty ? null : jsonDecode(body);
    } finally {
      client.close(force: true);
    }
  }

  Future<Object?> ask(String path) =>
      _get(_remote, path).timeout(const Duration(minutes: 2));

  Future<void> site(String what) => _get(_site, '/ctl?$what');

  Future<List<Map<String, Object?>>> log() async =>
      ((await _get(_site, '/log'))! as List).cast<Map<String, Object?>>();

  Future<void> _until(
    Future<bool> Function() isTrue, {
    required Future<String> Function() orSay,
    Duration limit = const Duration(minutes: 2),
  }) async {
    final waited = Stopwatch()..start();
    while (!await isTrue()) {
      if (waited.elapsed > limit) {
        fail('After ${limit.inSeconds} s: ${await orSay()}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  /// Starts [app] and waits until it answers. What was left there keeps its
  /// number.
  Future<void> open(_App app) async {
    await app.open();
    await _until(() async {
      try {
        return await ask('/state') is List;
      } on IOException {
        return false;
      }
    }, orSay: () async => "the app doesn't answer");
    await ask('/open?tab=downloads');
    if (_number > 0) return;
    for (final row in await _rows()) {
      if (row['i'] case final int i when i > _number) _number = i;
    }
    _first = _number + 1;
  }

  /// Takes this round's films off again, and the app's folder is its own.
  Future<void> end() async {
    for (var film = _first; film <= _number; film++) {
      final row = await this.row(film);
      if (row == null) continue;
      await order(film, row['phase'] == 'done' ? 'delete' : 'cancel');
    }
    await ask('/set?folder=');
  }

  Future<void> folder(String path) async {
    await Directory(path).create(recursive: true);
    final got = await ask('/set?folder=${Uri.encodeQueryComponent(path)}');
    expect(got, {'set': true});
  }

  Future<List<Map<String, Object?>>> _rows() async =>
      ((await ask('/state'))! as List).cast<Map<String, Object?>>();

  Future<Map<String, Object?>?> row(int film) async =>
      (await _rows()).where((it) => it['i'] == film).firstOrNull;

  Future<int> start(int mb) => _start('mb=$mb');

  Future<int> startStream(String name) => _start('list=$name/main.m3u8');

  Future<int> _start(String what) async {
    final film = ++_number;
    final got = await ask('/start?i=$film&$what&site=127.0.0.1:$_site');
    expect(got, {'started': 'started'});
    return film;
  }

  Future<void> order(int film, String what) async =>
      expect(await ask('/order?i=$film&do=$what'), {'done': what});

  Future<int> _sent(int film) async => [
    for (final line in await log())
      if (line['i'] == film) line['sent']! as int,
  ].fold<int>(0, (a, b) => a + b);

  Future<void> untilSent(int film, int mb) => _until(
    () async => await _sent(film) >= mb << 20,
    orSay: () async => 'not $mb MB of film $film were sent: ${await row(film)}',
  );

  Future<Map<String, Object?>> untilPhase(int film, Set<String> phases) async {
    Map<String, Object?>? is_;
    await _until(
      () async => phases.contains((is_ = await row(film))?['phase']),
      orSay: () async => 'film $film is $is_, not $phases',
      limit: const Duration(minutes: 4),
    );
    return is_!;
  }

  /// Waits until the [film] of [mb] megabytes is there, and compares it.
  Future<String> whole(int film, int mb) async {
    final row = await untilPhase(film, {'done', 'failed'});
    expect(row['phase'], 'done', reason: '$row');
    expect(await ask('/check?i=$film&mb=$mb'), {'file': 'right'});
    final again = await _sent(film) / (1 << 20) - mb;
    return 'right, ${again.toStringAsFixed(1)} MB sent twice';
  }
}
