// What the app and Discord's say to each other, over a real socket where there is
// one: a stand-in speaks as Discord does.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/discord/discord_line.dart';
import 'package:skystream/app/discord/discord_places.dart';

import 'support/stand_in_discord.dart';

const _id = '42';

/// Sockets as they are without a guard.
final class _Unguarded extends IOOverrides {}

Future<void> _until(bool Function() isSo) async {
  final end = DateTime.now().add(const Duration(seconds: 5));
  while (!isSo()) {
    if (DateTime.now().isAfter(end)) fail('it never came');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  group('A frame', () {
    test(
      'says what it is and how long, lowest byte first, in one piece',
      () async {
        final pipe = PipeToStandIn(StandInDiscord());
        final line = (await DiscordLine.open(pipe, _id))!;
        final hello = utf8.encode('{"v":1,"client_id":"$_id"}');
        expect(pipe.discord.bytes.takeBytes(), [
          ...[0, 0, 0, 0, hello.length, 0, 0, 0],
          ...hello,
        ]);

        line
          ..show({'type': 3, 'details': 'Harbour Lights'})
          ..show(null);
        final [_, shown, taken] = pipe.discord.told;
        expect((shown.kind, taken.kind), (1, 1));
        expect(shown.body, {
          'cmd': 'SET_ACTIVITY',
          'nonce': '1',
          'args': {
            'pid': pid,
            'activity': {'type': 3, 'details': 'Harbour Lights'},
          },
        });
        // Left out and not null: so Discord takes it away.
        expect(taken.body, {
          'cmd': 'SET_ACTIVITY',
          'nonce': '2',
          'args': {'pid': pid},
        });
        line.close();
      },
    );

    test('is read however it is cut', () async {
      final pipe = PipeToStandIn(StandInDiscord(isSilent: true));
      final opening = DiscordLine.open(pipe, _id);
      final all = [
        ...frameOf(3, {'n': 7}),
        ...frameOf(1, {'evt': 'READY'}),
      ];
      for (final byte in all) {
        pipe.says([byte]);
      }
      final line = await opening;
      expect(line, isNotNull);
      // "Are you there?" goes back as it came.
      expect(pipe.discord.told.last.kind, 4);
      expect(pipe.discord.told.last.body, {'n': 7});
      line!.close();
    });
  });

  group('There is no line', () {
    Future<PipeToStandIn> open(void Function(PipeToStandIn pipe) then) async {
      final pipe = PipeToStandIn(StandInDiscord(isSilent: true));
      final opening = DiscordLine.open(
        pipe,
        _id,
        within: const Duration(milliseconds: 50),
      );
      then(pipe);
      expect(await opening, isNull);
      expect(pipe.isClosed, isTrue);
      return pipe;
    }

    test('to what never answers', () => open((_) {}));
    test('to what goes at once', () => open((pipe) => pipe.breaks()));
    test(
      'where Discord knows no such app',
      () => open((pipe) => pipe.says(frameOf(2, {'code': 4000}))),
    );
    test(
      'to what speaks otherwise',
      () => open((pipe) => pipe.says(utf8.encode('HTTP/1.1 400 Bad Request'))),
    );
    test('to what answers without end', () {
      final head = Uint8List(8)
        ..buffer.asByteData().setUint32(0, 1, Endian.little)
        ..buffer.asByteData().setUint32(
          4,
          DiscordLine.longestFrame + 1,
          Endian.little,
        );
      return open((pipe) => pipe.says(head));
    });
  });

  for (final (what, frame, refusal) in [
    ('Discord says goodbye', frameOf(2, {'code': 4004, 'message': ''}), 4004),
    (
      'it refuses what it was told',
      frameOf(1, {
        'cmd': 'SET_ACTIVITY',
        'evt': 'ERROR',
        'data': {'code': 4006, 'message': ''},
      }),
      4006,
    ),
    (
      'it speaks nonsense',
      Uint8List.fromList([1, 0, 0, 0, 1, 0, 0, 0, 0]),
      null,
    ),
    (
      'it asks whether anybody is there with more than a few words',
      frameOf(3, 'a' * DiscordLine.longestPing),
      null,
    ),
    ('it is quit', null, null),
  ]) {
    test('A line is over when $what', () async {
      final pipe = PipeToStandIn(StandInDiscord());
      final line = (await DiscordLine.open(pipe, _id))!;
      frame == null ? pipe.breaks() : pipe.says(frame);
      await line.over;
      expect(line.refusal, refusal);
      expect(pipe.isClosed, isTrue);
      // Nothing comes of it any more.
      final before = pipe.discord.told.length;
      line.show(null);
      expect(pipe.discord.told, hasLength(before));
    });
  }

  test('A line is over when Discord asks without end', () async {
    final pipe = PipeToStandIn(StandInDiscord());
    final line = (await DiscordLine.open(pipe, _id))!;
    final ping = frameOf(3, {'a': 'b' * 1000});
    final most = DiscordLine.mostPings ~/ ping.length;
    for (var i = 0; i <= most; i++) {
      pipe.says(ping);
    }
    await line.over;
    expect(pipe.discord.told.where((it) => it.kind == 4), hasLength(most));
  });

  group('Over a socket', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('d'));
    tearDown(() => folder.deleteSync(recursive: true));

    /// The guard of all the tests holds such a socket for one that leaves this
    /// machine. That stays, so that no test finds a real Discord: here is only the
    /// one in [folder].
    void testThere(String what, Future<void> Function() body) =>
        test(what, () => IOOverrides.runWithIOOverrides(body, _Unguarded()));

    testThere('it finds the Discord that answers, and leaves it clean', () async {
      List<String> places() => discordPlaces(
        isWindows: false,
        isMac: true,
        environment: {'TMPDIR': folder.path},
      );
      expect(await openDiscordLine(_id, places: places()), isNull);

      // A file that a Discord left there as it crashed, and then one that runs.
      File('${folder.path}/discord-ipc-0').writeAsStringSync('');
      final there = await SocketStandIn.at('${folder.path}/discord-ipc-1');
      addTearDown(there.close);
      final line = (await openDiscordLine(_id, places: places()))!;
      line.show({'details': 'Harbour Lights'});
      await _until(() => there.discord.shown.length == 1);

      // What was said last still goes.
      line
        ..show(null)
        ..close();
      await _until(() => there.left.length == 1);
      expect(there.discord.shown, [
        {'details': 'Harbour Lights'},
        null,
      ]);
    });

    testThere('it goes nowhere that others can write', () async {
      final there = await SocketStandIn.at('${folder.path}/discord-ipc-0');
      addTearDown(there.close);
      for (final (mode, isOwn) in [
        ('777', false),
        ('720', false),
        ('700', true),
      ]) {
        await Process.run('chmod', [mode, folder.path]);
        final places = discordPlaces(
          isWindows: false,
          isMac: false,
          environment: {'XDG_RUNTIME_DIR': folder.path},
        );
        expect(places, isOwn ? isNotEmpty : isEmpty, reason: mode);
        final line = await openDiscordLine(
          _id,
          places: ['${folder.path}/discord-ipc-0'],
        );
        expect(line != null, isOwn, reason: mode);
        line?.close();
      }
      expect(there.discord.told.where((it) => it.kind == 0), hasLength(1));
    });

    testThere('it notices that Discord is quit', () async {
      final there = await SocketStandIn.at('${folder.path}/discord-ipc-0');
      final line = (await openDiscordLine(
        _id,
        places: ['${folder.path}/discord-ipc-0'],
      ))!;
      await there.close();
      await line.over;
      line.show(null);
    });
  }, skip: Platform.isWindows ? 'a pipe there, see the test for it' : false);

  test('It looks no further once it is wanted no more', () async {
    final looked = <String>[];
    var isWanted = true;
    final pipe = PipeToStandIn(StandInDiscord());
    final line = await openDiscordLine(
      _id,
      places: ['a', 'b', 'c'],
      isWanted: () => isWanted,
      pipeAt: (place) async {
        looked.add(place);
        if (place == 'a') return null;
        isWanted = false;
        return pipe;
      },
    );
    expect(line, isNull);
    expect(looked, ['a', 'b']);
    expect(pipe.discord.told, isEmpty);
    expect(pipe.isClosed, isTrue);
  });

  group('It looks', () {
    List<String> places(
      Map<String, String> environment, {
      bool isWindows = false,
      bool isMac = false,
    }) => discordPlaces(
      isWindows: isWindows,
      isMac: isMac,
      environment: environment,
    );

    test("on a Mac in the person's own folder", () {
      final all = places({'TMPDIR': '/own/T/'}, isMac: true);
      expect(all, hasLength(10));
      expect(all.first, '/own/T/discord-ipc-0');
      expect(all.last, '/own/T/discord-ipc-9');
    });

    test('on Linux also where Flatpak and Snap put it', () {
      final all = places({'XDG_RUNTIME_DIR': '/run/user/1000', 'TMPDIR': '/x'});
      expect(all.where((it) => it.endsWith('-0')), [
        '/run/user/1000/discord-ipc-0',
        '/run/user/1000/app/com.discordapp.Discord/discord-ipc-0',
        '/run/user/1000/snap.discord/discord-ipc-0',
        '/run/user/1000/app/com.discordapp.DiscordCanary/discord-ipc-0',
        '/run/user/1000/snap.discord-canary/discord-ipc-0',
      ]);
    });

    test('nowhere that anybody can write', () {
      expect(places({}), isEmpty);
      expect(places({'TMPDIR': '/tmp'}), isEmpty);
      expect(places({'XDG_RUNTIME_DIR': 'here'}), isEmpty);
      expect(places({}, isMac: true), isEmpty);
    });

    test('on Windows for its pipe', () {
      final all = places({}, isWindows: true);
      expect(all, hasLength(10));
      expect(all.first, r'\\.\pipe\discord-ipc-0');
    });
  });
}
