import 'dart:convert';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:skystream/features/remote/data/announcing_nearby.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

/// [Nearby] on Linux: Avahi, asked over the system's D-Bus.
///
/// Avahi isn't started for it. Where it isn't there or doesn't run, the person
/// wants it so.
final class LinuxNearby extends AnnouncingNearby {
  LinuxNearby({
    @visibleForTesting this._system = DBusClient.system,
    @visibleForTesting this._limit = const Duration(seconds: 5),
  });

  final DBusClient Function() _system;

  /// Avahi asks the network first whether somebody has the name, which takes it
  /// about a second.
  final Duration _limit;

  static const _groups = 'org.freedesktop.Avahi.EntryGroup';

  /// States of a group. Those below say that Avahi is still at it.
  static const _established = 2;
  static const _collision = 3;

  /// Of a network on which so many have one name something else is wrong.
  static const _mostNames = 10;

  @override
  Future<TakeBack> say({
    required String name,
    required String id,
    required int port,
  }) async {
    // Closing it takes back what was said over it, also when the app is killed.
    final client = _system();
    try {
      final server = DBusRemoteObject(
        client,
        name: 'org.freedesktop.Avahi',
        path: DBusObjectPath('/'),
      );
      Future<List<DBusValue>> ask(
        DBusRemoteObject whom,
        String interface,
        String what, [
        List<DBusValue> values = const [],
      ]) async =>
          (await whom
                  .callMethod(interface, what, values, noAutoStart: true)
                  .timeout(_limit))
              .returnValues;

      const servers = 'org.freedesktop.Avahi.Server';
      final path = (await ask(server, servers, 'EntryGroupNew')).single;
      final group = DBusRemoteObject(
        client,
        name: 'org.freedesktop.Avahi',
        path: path.asObjectPath(),
      );
      var called = name;
      for (var i = 0; i < _mostNames; i++) {
        // It can be through before the call's own answer is here.
        final settled =
            DBusSignalStream(
                  client,
                  interface: _groups,
                  name: 'StateChanged',
                  path: group.path,
                )
                .map((signal) => signal.values.first.asInt32())
                .firstWhere((state) => state >= _established)
              ..ignore();
        int state;
        try {
          await ask(group, _groups, 'AddService', [
            const DBusInt32(-1), // on every network,
            const DBusInt32(-1), // over IPv4 and IPv6
            const DBusUint32(0),
            DBusString(called),
            const DBusString(kRemoteService),
            const DBusString(''), // the usual domain
            const DBusString(''), // and this computer
            DBusUint16(port),
            DBusArray(DBusSignature('ay'), [
              DBusArray.byte(utf8.encode('$kRemoteServiceId=$id')),
            ]),
          ]);
          await ask(group, _groups, 'Commit');
          state = await settled.timeout(_limit);
        } on DBusMethodResponseException catch (error) {
          // Another program on this computer has the name.
          if (error.errorName != 'org.freedesktop.Avahi.CollisionError') {
            rethrow;
          }
          state = _collision;
        }
        if (state == _established) {
          return () async {
            try {
              // Else the name may still be taken when it is announced again.
              await ask(group, _groups, 'Free');
            } on Object {
              // Avahi has ended, and what it said with it.
            } finally {
              await client.close();
            }
          };
        }
        if (state != _collision) break;
        await ask(group, _groups, 'Reset');
        const next = 'GetAlternativeServiceName';
        final other = await ask(server, servers, next, [DBusString(called)]);
        called = other.single.asString();
      }
      throw NearbyFault.unavailable;
    } on Object {
      await client.close();
      rethrow;
    }
  }
}
