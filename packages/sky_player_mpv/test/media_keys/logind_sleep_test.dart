import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/media_keys/logind_sleep.dart';

const _name = 'org.freedesktop.login1';
const _manager = 'org.freedesktop.login1.Manager';

DBusClient _clientOf(DBusAddress address) =>
    DBusClient(address, authClient: DBusAuthClient(uid: '1000'));

/// systemd's logind, made up: it says when the computer goes to sleep. It gives
/// out no locks: those come from [_LockingClient].
final class _Logind extends DBusObject {
  _Logind() : super(DBusObjectPath('/org/freedesktop/login1'));

  /// What it was asked for.
  final asked = <List<Object?>>[];

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != _manager || call.name != 'Inhibit') {
      return DBusMethodErrorResponse.unknownMethod();
    }
    asked.add([for (final value in call.values) value.toNative()]);
    return DBusMethodErrorResponse.accessDenied();
  }

  Future<void> prepareForSleep(bool isBefore) =>
      emitSignal(_manager, 'PrepareForSleep', [DBusBoolean(isBefore)]);
}

/// It gets a lock where logind would give one. The bus of the tests is in this
/// process, and would keep each lock that goes over it.
final class _LockingClient extends DBusClient {
  _LockingClient(super.address, this.released)
    : super(authClient: DBusAuthClient(uid: '1000'));

  /// For each lock that it got, when it is let go. A lock is an end of a pipe.
  final List<Future<void>> released;

  /// How many times it was closed.
  int closed = 0;

  @override
  Future<void> close() async {
    await super.close();
    closed++;
  }

  @override
  Future<DBusMethodSuccessResponse> callMethod({
    String? destination,
    required DBusObjectPath path,
    String? interface,
    required String name,
    Iterable<DBusValue> values = const [],
    DBusSignature? replySignature,
    bool noReplyExpected = false,
    bool noAutoStart = false,
    bool allowInteractiveAuthorization = false,
  }) async {
    try {
      return await super.callMethod(
        destination: destination,
        path: path,
        interface: interface,
        name: name,
        values: values,
        replySignature: replySignature,
        noReplyExpected: noReplyExpected,
        noAutoStart: noAutoStart,
        allowInteractiveAuthorization: allowInteractiveAuthorization,
      );
    } on DBusMethodResponseException {
      if (name != 'Inhibit') rethrow;
      final pipe = await Pipe.create();
      released.add(pipe.read.drain<void>());
      final lock = ResourceHandle.fromWritePipe(pipe.write);
      return DBusMethodSuccessResponse([DBusUnixFd(lock)]);
    }
  }
}

void main() {
  late Directory folder;
  late DBusServer bus;
  late DBusAddress address;
  late DBusClient system;
  late _Logind logind;
  late List<String> log;

  /// How often the film was to pause, and until when that takes.
  late int slept;
  late Completer<void>? pausing;
  late List<Future<void>> released;
  final made = <LogindSleep>[];

  LogindSleep sleepWith({DBusClient Function()? connect}) {
    final sleep = LogindSleep(
      appName: 'The Player',
      onSleep: () async {
        slept++;
        await pausing?.future;
      },
      log: log.add,
      connect: connect ?? () => _LockingClient(address, released),
    );
    made.add(sleep);
    return sleep;
  }

  Future<void> until(bool Function() isSo) async {
    while (!isSo()) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  setUp(() async {
    log = [];
    slept = 0;
    pausing = null;
    released = [];
    folder = await Directory.systemTemp.createTemp('bus');
    bus = DBusServer();
    address = await bus.listenAddress(
      DBusAddress.unix(path: '${folder.path}/s'),
    );
    system = _clientOf(address);
    logind = _Logind();
    await system.registerObject(logind);
    await system.requestName(_name);
  });

  tearDown(() async {
    for (final sleep in made) {
      sleep.end();
    }
    made.clear();
    await system.close();
    await bus.close();
    await folder.delete(recursive: true);
  });

  test('it asks for a moment before the sleep, and hears of it', () async {
    sleepWith().begin();
    await until(() => released.length == 1);
    expect(logind.asked.single, [
      'sleep',
      'The Player',
      'Pauses the film first',
      'delay',
    ]);
    await logind.prepareForSleep(true);
    await until(() => slept == 1);
  });

  test(
    'the computer sleeps once the film has paused, and not before',
    () async {
      pausing = Completer();
      sleepWith().begin();
      await until(() => released.length == 1);
      var maySleep = false;
      final lock = released.single.then((_) => maySleep = true);
      await logind.prepareForSleep(true);
      await until(() => slept == 1);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(maySleep, isFalse);
      pausing!.complete();
      await lock;
    },
  );

  test('it waits a second at most', () async {
    pausing = Completer();
    sleepWith().begin();
    await until(() => released.length == 1);
    await logind.prepareForSleep(true);
    await released.single.timeout(const Duration(seconds: 3));
  });

  test('it asks again when the computer has woken, and that is no '
      'sleep', () async {
    sleepWith().begin();
    await until(() => released.length == 1);
    await logind.prepareForSleep(true);
    await released.single;
    await logind.prepareForSleep(false);
    await until(() => released.length == 2);
    expect(slept, 1);
  });

  test("a refusal doesn't keep it from hearing of the sleep", () async {
    sleepWith(connect: () => _clientOf(address)).begin();
    await until(() => log.isNotEmpty);
    expect(log.single, contains('does not wait'));
    await logind.prepareForSleep(true);
    await until(() => slept == 1);
  });

  test('without a film nobody listens, and nothing holds the '
      'computer', () async {
    final sleep = sleepWith()..begin();
    await until(() => released.length == 1);
    sleep.end();
    await released.single;
    await logind.prepareForSleep(true);
    sleep.begin();
    await until(() => released.length == 2);
    expect(slept, 0);
    await logind.prepareForSleep(true);
    await until(() => slept == 1);
  });

  test(
    'a film that has gone before the bus was there leaves no connection',
    () async {
      final client = _LockingClient(address, released);
      sleepWith(connect: () => client)
        ..begin()
        ..end();
      await until(() => released.length == 1);
      await released.single;
      // It would ask on the same connection, if there were one.
      await until(() => client.closed > 1);
    },
  );

  test('without a bus a film plays as before', () async {
    final sleep = sleepWith(
      connect: () => _clientOf(DBusAddress.unix(path: '/none')),
    )..begin();
    await until(() => log.isNotEmpty);
    sleep
      ..end()
      ..begin()
      ..end();
    expect(log.first, contains('Nobody says'));
  });
}
