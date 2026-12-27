/// What the player itself reads from a source's servers, asked for as the
/// local proxy asks for an engine.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings;

import '../../../common/net/net_providers.dart'
    show ClearanceHeaders, clearanceHeadersProvider, dohResolverProvider;
import 'proxy/cookie_jar.dart' show everyHostItsOwn;
import 'proxy/proxy_connect.dart' show DohConnections;
import 'proxy/proxy_session.dart' show ProxySession, ProxySessionSpec;
import 'proxy/upstream.dart' show fetchUpstream, sameOrigin;

/// The open player's [SourceReader]. The player's screen listens to it, which
/// keeps it, and its connections, until the last player closes.
final sourceReaderProvider = Provider.autoDispose<SourceReader>((ref) {
  final reader = SourceReader(
    names: () => ref.read(dohResolverProvider),
    clearance: ref.watch(clearanceHeadersProvider),
  );
  ref.onDispose(reader.close);
  return reader;
});

/// Reads a playlist or a subtitle file from the source's server: the address
/// goes out as it is written, each redirect gets the source's headers as
/// [fetchUpstream] says, and hosts are found as the proxy finds them.
class SourceReader {
  /// [names] is asked for with each request, and not before the first one.
  SourceReader({
    required DohResolver Function() names,
    required ClearanceHeaders clearance,
  }) : _names = names,
       _clearance = clearance;

  /// How long one connection may take to be made.
  static const Duration _connectTime = Duration(seconds: 8);

  final DohResolver Function() _names;
  final ClearanceHeaders _clearance;

  HttpClient? _client;

  /// The DNS that [_client] was made for.
  DohSettings? _dns;

  /// The clients from before a change of the DNS. One that is closed follows no
  /// redirect, so they stay until [close].
  final List<HttpClient> _former = [];
  bool _closed = false;

  /// What ends each body that is being read.
  final Set<void Function()> _reading = {};

  /// The body of what [url] answers to [headers]; null when nobody answers
  /// within [patience], and for any answer but a good one.
  ///
  /// Whoever gets a body listens to it, and hangs up by no longer doing so. It
  /// ends in an error when it breaks off, or is silent for [patience].
  Future<Stream<List<int>>?> open(
    Uri url,
    Map<String, String> headers, {
    required Duration patience,
  }) async {
    if (_closed) return null;
    // For its rules on what a source's headers may say, and for the cookies
    // that a redirect sets.
    final session = ProxySession(
      '',
      ProxySessionSpec(source: url, headers: headers),
      everyHostItsOwn,
    );
    try {
      final answer = await fetchUpstream(
        _clientNow(),
        method: 'GET',
        uri: url,
        headersFor: (hop) => _headersFor(session, hop, asked: url),
        onSetCookie: session.jar.store,
        keepSpelling: true,
        within: patience,
      );
      final status = answer.response.statusCode;
      if (status >= 200 && status < 300) {
        return _endedByClose(answer.body.timeout(patience));
      }
      await answer.body.listen(null).cancel();
    } catch (_) {
      // Not logged: the error's text can hold the address.
    }
    return null;
  }

  /// [body], which ends in an error with [close]. A client's end isn't enough:
  /// a body without a length is read from its connection, which the client has
  /// let go of.
  Stream<List<int>> _endedByClose(Stream<List<int>> body) {
    final given = StreamController<List<int>>(sync: true);
    given.onListen = () {
      late final void Function() end;
      final reading = body.listen(
        given.add,
        onError: given.addError,
        onDone: () {
          _reading.remove(end);
          unawaited(given.close());
        },
      );
      end = () {
        unawaited(reading.cancel());
        given.addError(const HttpException('The reader is closed'));
        unawaited(given.close());
      };
      given
        ..onPause = reading.pause
        ..onResume = reading.resume
        ..onCancel = () {
          _reading.remove(end);
          return reading.cancel();
        };
      if (_closed) return end();
      _reading.add(end);
    };
    return given.stream;
  }

  /// The headers for [hop], with the clearance that its site holds. That of
  /// another server than [asked]'s brings its agent: it holds under no other.
  List<(String, String)> _headersFor(
    ProxySession session,
    Uri hop, {
    required Uri asked,
  }) {
    final headers = {
      for (final (name, value) in session.headersFor(hop, asked: asked))
        name: value,
      // The client unpacks it.
      'Accept-Encoding': 'gzip',
    };
    if (!sameOrigin(hop, asked) && _clearance(hop, const {}).isNotEmpty) {
      headers.removeWhere((name, _) => name.toLowerCase() == 'user-agent');
    }
    return [
      for (final MapEntry(:key, :value) in _clearance(hop, headers).entries)
        (key, value),
    ];
  }

  /// The client for the next request. A change of the DNS makes a new one: the
  /// connections that the old one keeps lead where the old DNS said.
  HttpClient _clientNow() {
    final names = _names();
    final client = _client;
    if (client != null) {
      if (names.settings == _dns) return client;
      _former.add(client);
    }
    final made = HttpClient()..connectionTimeout = _connectTime;
    if (names.enabled) {
      made.connectionFactory = DohConnections(names.resolve).open;
    }
    _dns = names.settings;
    return _client = made;
  }

  /// Ends what is still being read, and every connection. From then on [open]
  /// gives nothing.
  void close() {
    _closed = true;
    final reading = [..._reading];
    _reading.clear();
    for (final end in reading) {
      end();
    }
    for (final client in [..._former, ?_client]) {
      client.close(force: true);
    }
  }
}
