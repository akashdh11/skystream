// Plan 4E (Task 4E-11a; 4E-R12): starting another maker's player, and saying
// whether it started, isn't there, or wouldn't.
//
// Each system is a stand-in here. The provider's real ones would open a player
// on the machine the tests run on, so no test starts anything through it.
import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_file/open_file.dart' show OpenResult, ResultType;
import 'package:path/path.dart' as p;
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/common/playback/external_start_android.dart';
import 'package:skystream/common/playback/external_start_command.dart';
import 'package:skystream/common/playback/external_start_ios.dart';
import 'package:skystream/common/playback/external_start_macos.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../features/title/support/play_fakes.dart' show quietly;

const _started = ExternalOutcome.started;
const _notInstalled = ExternalOutcome.notInstalled;
const _failed = ExternalOutcome.failed;

const _link = 'https://cdn.test/film.m3u8?key=k3y-in-the-link';
const _onAndroid = AndroidIntentCall(
  package: 'org.videolan.vlc',
  address: _link,
  extras: {
    'title': 'Glass Harbor',
    'position': 5400000,
    'headers': ['Authorization', 'Bearer t0ken', 'Cookie', 'sid=s3cret'],
    'android.media.intent.extra.HTTP_HEADERS': {'Cookie': 'sid=s3cret'},
  },
);
const _onIphone = IosAddressCall(
  'vlc-x-callback://x-callback-url/stream'
  '?url=https%3A%2F%2Fcdn.test%2Fa%252Fb%3Fkey%3Dk3y-in-the-link',
);
const _file = IosOpenInCall(
  '/private/Glass Harbor.mkv',
  scheme: 'vlc-x-callback',
);
const _onMac = MacOpenCall(app: 'IINA', address: _link);
const _command = CommandCall(
  command: 'mpv',
  paths: ['/opt/homebrew/bin/mpv', '/usr/local/bin/mpv'],
  arguments: [
    '--force-media-title=Glass Harbor',
    '--http-header-fields-append=Authorization: Bearer t0ken',
    '--http-header-fields-append=Cookie: sid=s3cret',
    '--',
    _link,
  ],
);
const _everyCall = <ExternalCall>[
  _onAndroid,
  _onIphone,
  _file,
  _onMac,
  _command,
];

/// An answer that never comes.
Future<T> _never<T>() => Completer<T>().future;

/// An error whose text holds what the player was given, as a channel's and a
/// process's do.
Never _tellAll() => throw ProcessException('mpv', _command.arguments, _link, 5);

/// A stand-in for each system, which notes what it is asked for. One that a
/// test gives no answer for throws, so the start is a failure.
final class _System {
  _System({this.canOpen, this.open, this.openIn, this.run, this.spawn});

  final Future<bool> Function()? canOpen;
  final Future<bool> Function()? open;
  final Future<OpenResult> Function()? openIn;
  final Future<ProcessResult> Function()? run;
  final Future<Process> Function(String program)? spawn;

  /// Everything it was asked for, in order.
  final List<Object> asked = [];

  late final starter = SystemExternalStarter(
    android: const AndroidPlayers(_channel),
    ios: IosPlayers(
      canOpen: (address) {
        asked.add('can $address');
        return canOpen!();
      },
      open: (address) {
        asked.add('open $address');
        return open!();
      },
      openIn: (path) {
        asked.add('open in $path');
        return openIn!();
      },
    ),
    macApps: MacPlayers((program, arguments) {
      asked.add([program, ...arguments]);
      return run!();
    }),
    commands: CommandPlayers((
      program,
      arguments, {
      mode = ProcessStartMode.normal,
    }) {
      // Not detached, it would end with the app.
      expect(mode, ProcessStartMode.detached);
      asked.add([program, ...arguments]);
      return spawn!(program);
    }),
  );

  Future<ExternalOutcome> start(ExternalCall call) => starter.start(call);
}

const _channel = MethodChannel('dev.akash.skystream/external_player');

/// Has the Android runner answer with [answer], or be without the channel when
/// it is null. Returns the calls it gets.
List<MethodCall> _runner(Future<Object?> Function()? answer) {
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    _channel,
    answer == null
        ? null
        : (call) {
            calls.add(call);
            return answer();
          },
  );
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  return calls;
}

final class _Started extends Fake implements Process {}

ProcessResult _exit(int code, [String stderr = '']) =>
    ProcessResult(1, code, '', stderr);

Future<Process> _noSuchFile([int code = 2]) =>
    Future.error(ProcessException('mpv', const [], 'No such file', code));

/// The outcome [start] has come to after [wait], or null while it has none.
ExternalOutcome? _after(
  Duration wait,
  Future<ExternalOutcome> Function() start,
) {
  ExternalOutcome? outcome;
  fakeAsync((time) {
    unawaited(start().then((value) => outcome = value));
    time.elapse(wait);
  });
  return outcome;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const almost = Duration(milliseconds: 9900);
  const limit = Duration(seconds: 10);

  group('on Android', () {
    test("the runner gets the call's fields, letter by letter", () async {
      final calls = _runner(() async => true);
      expect(await _System().start(_onAndroid), _started);
      expect(calls.single.method, 'start');
      expect(calls.single.arguments, {
        'package': 'org.videolan.vlc',
        'address': _link,
        'extras': _onAndroid.extras,
      });
    });

    test('its answer is the outcome, and any other is a failure', () async {
      for (final (answer, outcome) in [
        (true, _started),
        (false, _notInstalled),
        (null, _failed),
        ('true', _failed),
      ]) {
        _runner(() async => answer);
        expect(await _System().start(_onAndroid), outcome, reason: '$answer');
      }
      _runner(() => throw PlatformException(code: 'FAILED'));
      expect(await _System().start(_onAndroid), _failed);
    });

    test('a runner without the channel is a failure', () async {
      _runner(null);
      expect(await _System().start(_onAndroid), _failed);
    });

    test('no answer in ten seconds is a failure', () {
      _runner(_never<bool>);
      expect(_after(almost, () => _System().start(_onAndroid)), isNull);
      expect(_after(limit, () => _System().start(_onAndroid)), _failed);
    });
  });

  group('on an iPhone', () {
    test(
      "the player's address is asked for first, and opened as it is",
      () async {
        final system = _System(
          canOpen: () async => true,
          open: () async => true,
        );
        expect(await system.start(_onIphone), _started);
        expect(system.asked, [
          'can ${_onIphone.address}',
          'open ${_onIphone.address}',
        ]);
      },
    );

    test('one that nobody opens is a player that is not there', () async {
      final system = _System(canOpen: () async => false);
      expect(await system.start(_onIphone), _notInstalled);
      expect(system.asked, ['can ${_onIphone.address}']);
    });

    test('one that is not opened, or is no address, is a failure', () async {
      for (final system in [
        _System(canOpen: () async => true, open: () async => false),
        _System(canOpen: () async => true, open: () async => _tellAll()),
        _System(canOpen: () async => _tellAll()),
      ]) {
        expect(await system.start(_onIphone), _failed);
      }
      final system = _System();
      const broken = IosAddressCall('nplayer-https://cdn.test:port/a.mp4');
      expect(await system.start(broken), _failed);
      expect(system.asked, isEmpty);
    });

    test('no answer in ten seconds is a failure, and a late one opens '
        'nothing', () {
      expect(
        _after(almost, () => _System(canOpen: _never).start(_onIphone)),
        isNull,
      );
      final late = _System(
        canOpen: () => Future.delayed(const Duration(seconds: 11), () => true),
      );
      expect(
        _after(const Duration(seconds: 20), () => late.start(_onIphone)),
        _failed,
      );
      expect(late.asked, ['can ${_onIphone.address}']);
    });

    test('a person whom iOS asks first has a minute', () {
      Future<bool> yes() => Future.value(true);
      expect(
        _after(
          const Duration(seconds: 50),
          () => _System(
            canOpen: yes,
            open: () => Future.delayed(const Duration(seconds: 40), () => true),
          ).start(_onIphone),
        ),
        _started,
      );
      ExternalOutcome? after(Duration wait) => _after(
        wait,
        () => _System(canOpen: yes, open: _never).start(_onIphone),
      );
      expect(after(const Duration(seconds: 59)), isNull);
      expect(after(const Duration(minutes: 1)), _failed);
    });

    test('a file goes to "Open in", and only an open sheet counts', () async {
      Future<bool> yes() => Future.value(true);
      final system = _System(canOpen: yes, openIn: () async => OpenResult());
      expect(await system.start(_file), _started);
      expect(system.asked, [
        'can vlc-x-callback://',
        'open in /private/Glass Harbor.mkv',
      ]);
      for (final type in ResultType.values.where((t) => t != ResultType.done)) {
        final other = _System(
          canOpen: yes,
          openIn: () async => OpenResult(type: type),
        );
        expect(await other.start(_file), _failed, reason: type.name);
      }
      expect(
        _after(limit, () => _System(canOpen: yes, openIn: _never).start(_file)),
        _failed,
      );
    });

    test('a file whose player is not there brings up no sheet of other '
        'apps', () async {
      final system = _System(canOpen: () async => false);
      expect(await system.start(_file), _notInstalled);
      expect(system.asked, ['can vlc-x-callback://']);
      expect(
        _after(limit, () => _System(canOpen: _never).start(_file)),
        _failed,
      );
    });
  });

  group('on a Mac', () {
    test('an app is opened by its name', () async {
      final system = _System(run: () async => _exit(0));
      expect(await system.start(_onMac), _started);
      expect(system.asked, [
        ['/usr/bin/open', '-a', 'IINA', _link],
      ]);
    });

    test('one that is not found is not there, and any other end is a '
        'failure', () async {
      for (final (result, outcome) in [
        (_exit(1, "Unable to find application named 'IINA'\n"), _notInstalled),
        (_exit(1, 'The file /films/a.mkv does not exist.'), _failed),
        (_exit(1), _failed),
        (_exit(-9), _failed),
      ]) {
        final system = _System(run: () async => result);
        expect(await system.start(_onMac), outcome, reason: '${result.stderr}');
      }
      expect(await _System(run: () async => _tellAll()).start(_onMac), _failed);
    });

    test('no end in ten seconds is a failure', () {
      expect(_after(almost, () => _System(run: _never).start(_onMac)), isNull);
      expect(_after(limit, () => _System(run: _never).start(_onMac)), _failed);
    });
  });

  group('a command', () {
    test('is started by its name, and then by none of its paths', () async {
      final system = _System(spawn: (_) async => _Started());
      expect(await system.start(_command), _started);
      expect(system.asked, [
        ['mpv', ..._command.arguments],
      ]);
    });

    test('that the PATH does not know is started by the first of its paths '
        'that is there', () async {
      final system = _System(
        spawn: (program) async =>
            program == _command.paths.last ? _Started() : _noSuchFile(),
      );
      expect(await system.start(_command), _started);
      expect(system.asked, [
        ['mpv', ..._command.arguments],
        ['/opt/homebrew/bin/mpv', ..._command.arguments],
        ['/usr/local/bin/mpv', ..._command.arguments],
      ]);
    });

    test('that is nowhere is not there', () async {
      // No such file, no such folder on Windows, a file where a folder is due.
      for (final code in [2, 3, 20]) {
        final system = _System(spawn: (_) => _noSuchFile(code));
        expect(await system.start(_command), _notInstalled, reason: '$code');
        expect(system.asked, hasLength(3));
      }
    });

    test('that is there and does not start is a failure, once no path starts '
        'either', () async {
      // The first may not be run.
      Future<Process> spawn(String program) =>
          _noSuchFile(program == 'mpv' ? 13 : 2);
      final system = _System(spawn: spawn);
      expect(await system.start(_command), _failed);
      expect(system.asked, hasLength(3));
      final other = _System(
        spawn: (program) async =>
            program == 'mpv' ? spawn(program) : _Started(),
      );
      expect(await other.start(_command), _started);
      expect(other.asked, hasLength(2));
      expect(
        await _System(spawn: (_) async => throw StateError(_link))
            .start(_command),
        _failed,
      );
    });

    test('that gives no answer in ten seconds is a failure, and no second is '
        'started beside it', () {
      final system = _System(spawn: (_) => _never());
      expect(
        _after(const Duration(minutes: 5), () => system.start(_command)),
        _failed,
      );
      expect(system.asked, hasLength(1));
    });

    test('gets its arguments as they are, through no shell', () async {
      final folder = Directory.systemTemp.createTempSync('external_start');
      addTearDown(() => folder.deleteSync(recursive: true));
      final player = File(p.join(folder.path, 'a player'))
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'for a in "\$@"; do printf "%s\\0" "\$a"; done > "\$0.part"\n'
          'mv "\$0.part" "\$0.given"\n',
        );
      Process.runSync('/bin/chmod', ['+x', player.path]);
      const arguments = [
        '--start=5400',
        r'--title="a" & $(touch x) `touch x` | > < ; %PATH% $HOME',
        "it's",
        '',
        'a\nb',
        '--',
        'https://cdn.test/चलचित्र "q".mp4?a=1&b=2#c',
      ];
      final outcome = await const CommandPlayers(Process.start).start(
        CommandCall(
          command: 'no-such-player-4e11a',
          paths: [p.join(folder.path, 'none'), player.path],
          arguments: arguments,
        ),
      );
      expect(outcome, _started);
      final given = File('${player.path}.given');
      final waited = Stopwatch()..start();
      while (!given.existsSync() && waited.elapsed.inSeconds < 60) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(given.readAsStringSync().split('\u0000'), [...arguments, '']);
      expect(
        await const CommandPlayers(Process.start).start(
          CommandCall(
            command: 'no-such-player-4e11a',
            paths: [p.join(folder.path, 'none'), p.join(player.path, 'x')],
            arguments: arguments,
          ),
        ),
        _notInstalled,
      );
    }, testOn: 'mac-os || linux');
  });

  group('a second start', () {
    test('of what still starts starts nothing more, and ends as the first '
        'does', () async {
      final first = Completer<ProcessResult>();
      final system = _System(run: () => first.future);
      final both = [
        system.start(_onMac),
        // Built again, as a second press does.
        system.start(MacOpenCall(app: _onMac.app, address: _onMac.address)),
      ];
      await pumpEventQueue();
      expect(system.asked, hasLength(1));
      first.complete(_exit(0));
      expect(await Future.wait(both), [_started, _started]);
      // Once it has started, the next is a new one.
      expect(await system.start(_onMac), _started);
      expect(system.asked, hasLength(2));
    });

    test('of another call goes its own way', () async {
      final first = Completer<ProcessResult>();
      final system = _System(
        run: () => first.future,
        spawn: (_) async => _Started(),
      );
      final slow = system.start(_onMac);
      expect(await system.start(_command), _started);
      first.complete(_exit(1, "Unable to find application named 'IINA'"));
      expect(await slow, _notInstalled);
    });
  });

  test(
    'the log names the player and the outcome, and never what it was '
    'given',
    () => quietly(() async {
      Future<Object?> tell() async => throw PlatformException(
        code: 'FAILED',
        message: _link,
        details: 'Authorization: Bearer t0ken',
      );
      _runner(tell);
      final failing = _System(
        canOpen: () async => _tellAll(),
        openIn: () async =>
            OpenResult(type: ResultType.error, message: _file.path),
        run: () async => _exit(1, 'The file $_link does not exist.'),
        spawn: (_) async => _tellAll(),
      );
      for (final call in _everyCall) {
        expect(await failing.start(call), _failed);
      }
      _runner(() async => true);
      final starting = _System(
        canOpen: () async => true,
        open: () async => true,
        openIn: () async => OpenResult(),
        run: () async => _exit(1, "Unable to find application named 'IINA'"),
        spawn: (_) async => _Started(),
      );
      for (final call in _everyCall) {
        await starting.start(call);
      }
      final log = [for (final entry in talker.history) '${entry.message}'];
      expect(log, hasLength(2 * _everyCall.length));
      for (final (line, words) in [
        (0, ['org.videolan.vlc', 'failed']),
        (1, ['vlc-x-callback', 'failed']),
        (2, ['vlc-x-callback', 'failed']),
        (3, ['IINA', 'failed']),
        (4, ['mpv', 'failed']),
        (5, ['org.videolan.vlc', 'started']),
        (8, ['IINA', 'not installed']),
      ]) {
        expect(log[line], stringContainsInOrder(words));
      }
      for (final entry in talker.history) {
        for (final secret in [
          'cdn.test',
          'k3y',
          'Glass',
          'Authorization',
          't0ken',
          'Cookie',
          's3cret',
          '/private',
        ]) {
          expect(
            entry.generateTextMessage(),
            isNot(contains(secret)),
            reason: secret,
          );
        }
      }
    }),
  );

  // An extension chose the address, and a shell would read it as a command. The
  // starters' ways into the system are its own calls, which no test can listen
  // to, so this reads the code (v2 had `cmd /c start` with `runInShell`).
  test('no player is started through a shell', () {
    final files = [
      for (final file in Directory('lib/common/playback').listSync())
        if (file is File && p.basename(file.path).startsWith('external_')) file,
    ];
    expect(
      files.map((file) => p.basename(file.path)),
      contains('external_start_command.dart'),
    );
    for (final file in files) {
      final code = file
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      for (final shell in ['runInShell', "'cmd", '/bin/sh', 'powershell']) {
        expect(code, isNot(contains(shell)), reason: file.path);
      }
    }
  });

  test('the app has one starter', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      container.read(externalStarterProvider),
      same(container.read(externalStarterProvider)),
    );
  });
}
