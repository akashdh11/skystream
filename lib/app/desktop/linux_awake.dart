import 'dart:io' show RandomAccessFile;

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:skystream/app/desktop/system_awake.dart';

/// Keeps Linux awake: by the desktop's portal, or by logind where there is none, or
/// where its desktop can't.
///
/// Each hold has a connection of its own, or a file. When that is closed the
/// system lets go, whatever went wrong before, and also when the app is killed. A
/// further [hold] makes a new one and closes the one before, for a portal that has
/// started anew knows nothing of it. It isn't asked for the battery.
final class LinuxAwake implements SystemAwake {
  LinuxAwake({
    @visibleForTesting DBusClient Function() session = DBusClient.session,
    @visibleForTesting DBusClient Function() system = DBusClient.system,
    @visibleForTesting this._limit = const Duration(seconds: 10),
  }) : _session = session,
       _system = system;

  final DBusClient Function() _session;
  final DBusClient Function() _system;

  /// A desktop that doesn't answer holds nothing up for longer.
  final Duration _limit;
  static const String _reason = 'Downloading';

  DBusClient? _portal;
  RandomAccessFile? _lock;

  @override
  Future<void> hold() async {
    final (portal, lock) = (_portal, _lock);
    try {
      _portal = await _askPortal();
      _lock = null;
    } on Object {
      _lock = await _askLogind();
      _portal = null;
    }
    await portal?.close();
    await lock?.close();
  }

  Future<DBusClient> _askPortal() async {
    final client = _session();
    try {
      const sleep = 4;
      // The call only says that somebody was asked. The desktop's answer is a
      // signal, to this connection alone, and can be here before the call's: 0 is
      // yes. Some desktops can only keep the screen on, and say no.
      final answer = DBusSignalStream(
        client,
        interface: 'org.freedesktop.portal.Request',
        name: 'Response',
      ).first..ignore();
      await DBusRemoteObject(
            client,
            name: 'org.freedesktop.portal.Desktop',
            path: DBusObjectPath('/org/freedesktop/portal/desktop'),
          )
          .callMethod('org.freedesktop.portal.Inhibit', 'Inhibit', [
            const DBusString(''),
            const DBusUint32(sleep),
            DBusDict.stringVariant({'reason': const DBusString(_reason)}),
          ], replySignature: DBusSignature('o'))
          .timeout(_limit);
      final said = (await answer.timeout(_limit)).values.firstOrNull;
      if (said != const DBusUint32(0)) throw const _NotTaken();
      return client;
    } on Object {
      await client.close();
      rethrow;
    }
  }

  Future<RandomAccessFile> _askLogind() async {
    final client = _system();
    try {
      final answer =
          await DBusRemoteObject(
                client,
                name: 'org.freedesktop.login1',
                path: DBusObjectPath('/org/freedesktop/login1'),
              )
              .callMethod('org.freedesktop.login1.Manager', 'Inhibit', const [
                // Not `sleep`: that would also stop whoever presses "Suspend". It
                // holds logind's own idle time and the idle daemons that go by it.
                // Some desktops take it for the screen's as well.
                DBusString('idle'),
                DBusString('SkyStream'),
                DBusString(_reason),
                DBusString('block'),
              ], replySignature: DBusSignature('h'))
              .timeout(_limit);
      return (answer.returnValues.single as DBusUnixFd).handle.toFile();
    } finally {
      await client.close();
    }
  }

  @override
  Future<void> release() async {
    final portal = _portal, lock = _lock;
    _portal = null;
    _lock = null;
    await portal?.close();
    await lock?.close();
  }
}

/// The desktop's portal is there, and its desktop doesn't do it.
final class _NotTaken implements Exception {
  const _NotTaken();
}
