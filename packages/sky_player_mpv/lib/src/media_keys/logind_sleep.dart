import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';

import 'system_sleep.dart';

/// Linux: logind tells it on the system bus (`PrepareForSleep`), and waits for
/// those who have asked it to, five seconds at most as a rule.
///
/// Without a bus or without logind nobody says it, and nothing else changes.
final class LogindSleep implements SystemSleep {
  LogindSleep({
    required this.appName,
    required Future<void> Function() onSleep,
    required void Function(String line) log,
    this._connect = DBusClient.system,
  }) : _onSleep = Zone.current.bindCallback(onSleep),
       _log = Zone.current.bindUnaryCallback(log);

  final String appName;
  final Future<void> Function() _onSleep;
  final void Function(String line) _log;
  final DBusClient Function() _connect;

  _Watch? _watch;

  @override
  void begin() => _watch ??= _Watch(this)..start();

  @override
  void end() {
    _watch?.end();
    _watch = null;
  }
}

/// One connection to the bus.
final class _Watch {
  _Watch(this._sleep);

  final LogindSleep _sleep;

  /// How long the bus may take over an answer. It is on this computer.
  static const _patience = Duration(seconds: 10);

  /// How long the computer may wait with its sleep.
  static const _moment = Duration(seconds: 1);

  /// A zone of its own: when a bus dies, some errors of the package reach
  /// nobody else.
  late final _zone = Zone.current.fork(
    specification: ZoneSpecification(
      handleUncaughtError: (_, _, _, error, _) => _fail(error),
    ),
  );

  DBusClient? _client;
  bool _hasEnded = false;

  /// While this is open, logind waits with the sleep.
  RandomAccessFile? _delay;

  static final _path = DBusObjectPath('/org/freedesktop/login1');
  static const _name = 'org.freedesktop.login1';
  static const _manager = 'org.freedesktop.login1.Manager';

  void start() => _zone.run(() async {
    try {
      final client = _client = _sleep._connect();
      DBusSignalStream(
        client,
        sender: _name,
        path: _path,
        interface: _manager,
        name: 'PrepareForSleep',
        signature: DBusSignature('b'),
      ).listen(
        (signal) => _onSignal(isBefore: signal.values.single.asBoolean()),
      );
      await _askToWait();
    } on Object catch (error) {
      _fail(error);
    } finally {
      // If the film went while the bus was still being asked for, there was
      // nothing to close yet.
      if (_hasEnded) await _client?.close();
    }
  });

  Future<void> _onSignal({required bool isBefore}) async {
    if (_hasEnded) return;
    if (!isBefore) return _askToWait();
    // A film that is still being opened pauses only once it is there.
    await _sleep._onSleep().timeout(_moment, onTimeout: () {});
    await _letGo();
  }

  /// Asks logind to wait for a moment before the next sleep. Where it refuses,
  /// the film pauses a little later, but before the sound is off.
  Future<void> _askToWait() async {
    if (_delay != null) return;
    final DBusMethodSuccessResponse reply;
    try {
      reply = await _client!
          .callMethod(
            destination: _name,
            path: _path,
            interface: _manager,
            name: 'Inhibit',
            values: [
              const DBusString('sleep'),
              DBusString(_sleep.appName),
              const DBusString('Pauses the film first'),
              const DBusString('delay'),
            ],
            replySignature: DBusSignature('h'),
          )
          .timeout(_patience);
    } on DBusMethodResponseException catch (error) {
      return _sleep._log('The system does not wait before it sleeps: $error');
    }
    _delay = reply.values.single.asUnixFd().toFile();
    // The film has gone meanwhile.
    if (_hasEnded) await _letGo();
  }

  Future<void> _letGo() async {
    final delay = _delay;
    _delay = null;
    await delay?.close();
  }

  void _fail(Object error) {
    if (_hasEnded) return;
    _sleep._log('Nobody says when the computer goes to sleep: $error');
    end();
  }

  void end() {
    if (_hasEnded) return;
    _hasEnded = true;
    _zone.run(() async {
      await _letGo();
      await _client?.close();
    });
  }
}
