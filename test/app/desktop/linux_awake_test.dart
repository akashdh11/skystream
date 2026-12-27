// Plan 5D, 5D-10: Linux stays awake by the desktop's portal, or by logind.
import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/linux_awake.dart';

/// The portal's or logind's end, which writes down what it is asked.
final class _Desk extends DBusObject {
  _Desk(String path, this._answer) : super(DBusObjectPath(path));

  final Future<DBusMethodResponse> Function() _answer;

  /// What the desktop then says of it: 0 is yes, and null is nothing.
  int? says = 0;
  final List<(String, String, List<Object?>)> asked = [];

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) {
    asked.add((
      call.interface ?? '',
      call.name,
      [for (final value in call.values) value.toNative()],
    ));
    // Quicker than the call's own answer, as it may be.
    if (says case final says? when call.interface!.endsWith('.Inhibit')) {
      unawaited(
        client!.emitSignal(
          destination: call.sender,
          path: DBusObjectPath('/org/freedesktop/portal/desktop/request/1/a'),
          interface: 'org.freedesktop.portal.Request',
          name: 'Response',
          values: [DBusUint32(says), DBusDict.stringVariant(const {})],
        ),
      );
    }
    return _answer();
  }
}

void main() {
  late Directory folder;
  late DBusServer bus;
  late DBusAddress address;
  final clients = <DBusClient>[];

  setUp(() async {
    // A socket's path may have about a hundred signs.
    folder = await Directory('/tmp').createTemp('awake');
    bus = DBusServer();
    address = await bus.listenAddress(
      DBusAddress.unix(path: '${folder.path}/s'),
    );
  });
  tearDown(() async {
    for (final client in clients) {
      await client.close();
    }
    clients.clear();
    await bus.close();
    await folder.delete(recursive: true);
  });

  /// Signs in as somebody, which the package can't find out by itself on a Mac.
  DBusClient client() {
    final client = DBusClient(address, authClient: DBusAuthClient(uid: '1000'));
    clients.add(client);
    return client;
  }

  Future<_Desk> desk(
    String name,
    String path,
    Future<DBusMethodResponse> Function() answer,
  ) async {
    final desk = _Desk(path, answer);
    final its = client();
    await its.requestName(name);
    await its.registerObject(desk);
    return desk;
  }

  Future<_Desk> portal(Future<DBusMethodResponse> Function() answer) => desk(
    'org.freedesktop.portal.Desktop',
    '/org/freedesktop/portal/desktop',
    answer,
  );

  Future<DBusMethodResponse> taken() async => DBusMethodSuccessResponse([
    DBusObjectPath('/org/freedesktop/portal/desktop/request/1/a'),
  ]);

  /// How many are connected to the bus.
  Future<int> connected(DBusClient by) async =>
      (await by.listNames()).where((name) => name.startsWith(':')).length;

  LinuxAwake awake({DBusClient Function()? system}) => LinuxAwake(
    session: client,
    system: system ?? () => fail('logind is only for want of a portal'),
  );

  test('the portal is asked that the computer does not sleep, and one '
      'connection holds it, a new one each time', () async {
    final desk = await portal(taken);
    final watcher = client();
    final before = await connected(watcher);
    final it = awake();
    await it.hold();
    expect(desk.asked, hasLength(1));
    final (interface, name, values) = desk.asked.single;
    expect((interface, name), ('org.freedesktop.portal.Inhibit', 'Inhibit'));
    // 4 is the sleep. The screen would be 8.
    expect(values, [
      '',
      4,
      {'reason': 'Downloading'},
    ]);
    expect(await connected(watcher), before + 1);
    // The portal may have started anew, and knows of nothing then.
    await it.hold();
    expect(desk.asked, hasLength(2));
    await pumpEventQueue();
    expect(await connected(watcher), before + 1);

    await it.release();
    await it.release();
    await pumpEventQueue();
    expect(await connected(watcher), before);
    await it.hold();
    expect(desk.asked, hasLength(3));
    await it.release();
  });

  Future<_Desk> logindThere() async {
    final file = File('${folder.path}/lock')..writeAsStringSync('lock');
    return desk(
      'org.freedesktop.login1',
      '/org/freedesktop/login1',
      () async => DBusMethodSuccessResponse([
        DBusUnixFd(ResourceHandle.fromFile(file.openSync())),
      ]),
    );
  }

  test('a desktop that says no to its portal does not hold it: logind '
      'does', () async {
    final desk = await portal(taken);
    final logind = await logindThere();
    final watcher = client();
    final before = await connected(watcher);
    final it = awake(system: client);
    desk.says = 2;
    await it.hold();
    expect((desk.asked.length, logind.asked.length), (1, 1));
    await pumpEventQueue();
    expect(await connected(watcher), before);
    // Another desktop has been started since.
    desk.says = 0;
    await it.hold();
    expect((desk.asked.length, logind.asked.length), (2, 1));
    await pumpEventQueue();
    expect(await connected(watcher), before + 1);
    await it.release();
  });

  test('nor does one that never answers', () async {
    (await portal(taken)).says = null;
    final logind = await logindThere();
    final it = LinuxAwake(
      session: client,
      system: client,
      limit: const Duration(milliseconds: 200),
    );
    await it.hold();
    expect(logind.asked, hasLength(1));
    await it.release();
  });

  test('without a portal logind is asked, and its file is kept open', () async {
    final logind = await logindThere();
    final watcher = client();
    final before = await connected(watcher);
    final it = awake(system: client);
    await it.hold();
    final (interface, name, values) = logind.asked.single;
    expect((interface, name), ('org.freedesktop.login1.Manager', 'Inhibit'));
    // A person who presses "Suspend" is obeyed.
    expect(values, ['idle', 'SkyStream', 'Downloading', 'block']);
    await pumpEventQueue();
    expect(await connected(watcher), before);
    await it.hold();
    await it.release();
    await it.hold();
    expect(logind.asked, hasLength(3));
    await it.release();
  });

  test('where nobody answers it fails, and leaves nothing open', () async {
    final watcher = client();
    final before = await connected(watcher);
    final it = awake(system: client);
    await expectLater(it.hold(), throwsA(isA<DBusErrorException>()));
    await pumpEventQueue();
    expect(await connected(watcher), before);
    await it.release();
  });
}
