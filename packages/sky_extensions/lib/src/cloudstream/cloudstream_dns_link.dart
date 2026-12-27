/// DNS over HTTPS in the CloudStream engine, the app's side (plan NP-05, Task
/// 15A), as one of the runtime's engine listeners.
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client, Cs3EngineException;
import 'package:sky_net/sky_net.dart' show DohResolver;

import '../logging/extension_log.dart';
import 'cloudstream_engine_listener.dart';

/// Links the CloudStream engine to the app's [DohResolver]: while DNS over
/// HTTPS is on, the engine asks the app where a host is, so an extension's
/// requests reach the sites the app's own reach. The runtime builds one, with
/// the resolver when it has one, and tells it of every engine's start, events
/// and stop.
/// - Every engine start tells the engine whether it is on (`setDns`), before
///   any call, off as well: Android's engine outlives a runtime, and may have
///   been told otherwise. Settings that aren't read yet are waited for, 1 s at
///   most.
/// - A change of the settings is told to the running engine, from one service
///   to another too: the engine then forgets the addresses it has. One send at
///   a time, 10 s at most each; what changes during one is told once, after
///   it.
/// - Every question of the engine's (`dnsRequest`) is answered (`dnsReply`)
///   with the address the resolver gives, a blocked host's `0.0.0.0` as it
///   is, or without one, when there is none, the resolver fails or the
///   question can't be read: an extension's request waits up to 5 s for it.
///
/// With no resolver the engine is told nothing, and its questions are answered
/// without an address.
///
/// Its log lines carry labels and error types alone, never a host, an address
/// or the service, whose own address can name a person.
final class CloudStreamDnsLink implements CloudStreamEngineListener {
  CloudStreamDnsLink(this._resolver, {this._log}) {
    _changes = _resolver?.settingsChanges.listen(
      (_) => _changed(),
      onError: (Object _) {},
    );
  }

  final DohResolver? _resolver;
  final ExtensionLog? _log;

  /// The resolver's changes, heard from the making to [close].
  StreamSubscription<void>? _changes;

  /// The engine running now, from its start to its stop.
  _Listening? _engine;

  bool _closed = false;

  /// How long an engine's start waits for the settings to be read.
  static const _readyWait = Duration(seconds: 1);

  /// How long each send is waited for.
  static const _sendWait = Duration(seconds: 10);

  @override
  Future<void> engineStarted(Cs3Client client) async {
    final resolver = _resolver;
    if (_closed || resolver == null) return;
    // Telling from here on: what the settings turn out to be goes out once.
    final engine = _engine = _Listening(client)..telling = true;
    await resolver.ready.timeout(_readyWait, onTimeout: () {});
    await _tell(engine, resolver);
  }

  @override
  void onEvent(Cs3Client client, Map<String, dynamic> event) {
    if (_closed || event['event'] != 'dnsRequest') return;
    final rid = event['rid'];
    final host = event['host'];
    final readable = host is String && host.isNotEmpty;
    if (rid is! num || !readable) {
      _warn(
        'the CloudStream engine asked for a DNS over HTTPS address in a '
        'way this app cannot read',
      );
    }
    if (rid is num) {
      unawaited(_answer(client, rid.toInt(), readable ? host : null));
    }
  }

  @override
  void engineStopped(Cs3Client client) {
    if (identical(_engine?.client, client)) _engine = null;
  }

  /// Lets go of the resolver's changes and of the engine, standing in for that
  /// engine's [engineStopped], which the runtime's close never sends. Nothing
  /// more is sent: not a change still to be told, nor the answer to a question
  /// under way.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _engine = null;
    // Not waited for: a stream still waiting to start may not end at once.
    unawaited(_changes?.cancel());
  }

  /// The settings changed: the running engine is told, after the send under
  /// way when there is one. With no engine running, nobody is, and none is
  /// started for it: the next one is told as it starts.
  void _changed() {
    final engine = _engine;
    final resolver = _resolver;
    if (engine == null || resolver == null) return;
    if (engine.telling) {
      engine.changed = true;
    } else {
      unawaited(_tell(engine, resolver));
    }
  }

  /// Tells [engine] whether DNS over HTTPS is on, and again as long as the
  /// settings changed meanwhile.
  Future<void> _tell(_Listening engine, DohResolver resolver) async {
    engine.telling = true;
    do {
      engine.changed = false;
      await _send(engine.client, 'setDns', {
        'on': resolver.enabled,
      }, 'whether DNS over HTTPS is on');
    } while (engine.changed);
    engine.telling = false;
  }

  /// Answers [client]'s question [rid] with [host]'s address, or without one:
  /// at once when [host] is null.
  Future<void> _answer(Cs3Client client, int rid, String? host) async {
    String? address;
    if (host != null) {
      try {
        address = await _resolver?.resolve(host);
      } on Object catch (error) {
        _warn(
          "the CloudStream engine's question for a DNS over HTTPS address was "
          'answered without one: the app failed on it (${error.runtimeType})',
        );
      }
    }
    await _send(client, 'dnsReply', {
      'rid': rid,
      'address': ?address,
    }, 'a DNS over HTTPS address');
  }

  /// Sends [method] to [client] with [params], waiting 10 s at most. A failure
  /// is logged as [what] with its error's type alone. Never fails. An engine
  /// that has stopped is sent nothing, nor is any once the link has closed.
  Future<void> _send(
    Cs3Client client,
    String method,
    Map<String, Object?> params,
    String what,
  ) async {
    if (_closed || !client.isRunning) return;
    try {
      await client.request(method, params).result.timeout(_sendWait);
    } on Object catch (error) {
      if (!_closed && client.isRunning) {
        _warn('the CloudStream engine was not told $what (${_kindOf(error)})');
      }
    }
  }

  /// [error] by its type alone: an engine's error by the class it names.
  static String _kindOf(Object error) =>
      error is Cs3EngineException ? error.type : '${error.runtimeType}';

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the link.
    }
  }
}

/// An engine that is told the settings.
final class _Listening {
  _Listening(this.client);

  final Cs3Client client;

  /// Whether it is being told now.
  bool telling = false;

  /// Whether the settings changed since the send under way began.
  bool changed = false;
}
