import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/data/linux_nearby.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

/// Avahi's end, with one group for each that is asked for.
final class _Avahi extends DBusObject {
  _Avahi() : super(DBusObjectPath('/'));

  final List<_Group> groups = [];

  /// The names that others have on the network, and on this computer.
  final Set<String> onNetwork = {};
  final Set<String> here = {};

  /// Whether it never says that a service is announced.
  bool isMute = false;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.name == 'EntryGroupNew') {
      final group = _Group(this, groups.length + 1);
      groups.add(group);
      await client!.registerObject(group);
      return DBusMethodSuccessResponse([group.path]);
    }
    expect(call.name, 'GetAlternativeServiceName');
    return DBusMethodSuccessResponse([
      DBusString('${call.values.single.asString()} #2'),
    ]);
  }
}

final class _Group extends DBusObject {
  _Group(this._avahi, int number)
    : super(DBusObjectPath('/Client1/EntryGroup$number'));

  final _Avahi _avahi;
  final List<String> asked = [];
  List<Object?> service = const [];
  String _name = '';

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    asked.add(call.name);
    switch (call.name) {
      case 'AddService':
        service = [for (final value in call.values) value.toNative()];
        _name = call.values[3].asString();
        if (_avahi.here.contains(_name)) {
          return DBusMethodErrorResponse(
            'org.freedesktop.Avahi.CollisionError',
            [const DBusString('Local name collision')],
          );
        }
      case 'Commit':
        if (_avahi.isMute) break;
        final isTaken = _avahi.onNetwork.contains(_name);
        for (final state in [1, isTaken ? 3 : 2]) {
          await emitSignal('org.freedesktop.Avahi.EntryGroup', 'StateChanged', [
            DBusInt32(state),
            const DBusString(''),
          ]);
        }
    }
    return DBusMethodSuccessResponse();
  }
}

void main() {
  late Directory folder;
  late DBusServer bus;
  late DBusAddress address;
  late LinuxNearby nearby;
  final clients = <DBusClient>[];
  var opened = 0;

  /// Signs in as somebody, which the package can't find out by itself on a Mac.
  DBusClient client() {
    opened++;
    final client = DBusClient(address, authClient: DBusAuthClient(uid: '1000'));
    clients.add(client);
    return client;
  }

  setUp(() async {
    // A socket's path may have about a hundred signs.
    folder = await Directory('/tmp').createTemp('nearby');
    bus = DBusServer();
    address = await bus.listenAddress(
      DBusAddress.unix(path: '${folder.path}/s'),
    );
    nearby = LinuxNearby(
      system: client,
      limit: const Duration(milliseconds: 500),
    );
    opened = 0;
  });
  tearDown(() async {
    for (final client in clients) {
      await client.close();
    }
    clients.clear();
    await bus.close();
    await folder.delete(recursive: true);
  });

  Future<_Avahi> avahi() async {
    final avahi = _Avahi();
    final its = client();
    await its.requestName('org.freedesktop.Avahi');
    await its.registerObject(avahi);
    return avahi;
  }

  Future<void> announce([String name = 'Living room']) =>
      nearby.announce(name: name, id: 'ab', port: 4711);

  test('says its name, its port and its id, and takes it back', () async {
    final it = await avahi();
    await announce();
    final group = it.groups.single;
    expect(group.service, [
      -1,
      -1,
      0,
      'Living room',
      '_skystream-rc._tcp',
      '',
      '',
      4711,
      [utf8.encode('id=ab')],
    ]);
    expect(group.asked, ['AddService', 'Commit']);
    await nearby.withdraw();
    await nearby.withdraw();
    expect(group.asked, ['AddService', 'Commit', 'Free']);
  });

  test('a second announcement takes the place of the first', () async {
    final it = await avahi();
    await announce('One');
    await announce('Two');
    expect(it.groups, hasLength(2));
    expect(it.groups.first.asked.last, 'Free');
    expect(it.groups.last.service[3], 'Two');
    expect(it.groups.last.asked, ['AddService', 'Commit']);
  });

  test('takes the name that Avahi proposes where another has it', () async {
    final it = await avahi();
    it.onNetwork.add('Living room');
    it.here.add('Living room #2');
    await announce();
    final group = it.groups.single;
    expect(group.service[3], 'Living room #2 #2');
    expect(group.asked, [
      ...['AddService', 'Commit', 'Reset'],
      ...['AddService', 'Reset'],
      ...['AddService', 'Commit'],
    ]);
  });

  test('says so without Avahi, and where it never answers', () async {
    await expectLater(announce(), throwsA(NearbyFault.unavailable));
    final it = await avahi();
    it.isMute = true;
    await expectLater(announce(), throwsA(NearbyFault.unavailable));
    it.isMute = false;
    await announce();
  });

  test('says so without a system bus', () async {
    final alone = LinuxNearby(
      system: () => DBusClient(DBusAddress.unix(path: '${folder.path}/none')),
    );
    await expectLater(
      alone.announce(name: 'One', id: 'ab', port: 4711),
      throwsA(NearbyFault.unavailable),
    );
  });

  test(
    'opens nothing before the first announcement, and finds nobody',
    () async {
      await nearby.withdraw();
      expect(await nearby.find().toList(), [isEmpty]);
      expect(opened, 0);
    },
  );
}
