/// A client whose kept connections are never old (plan NP-05).
library;

import 'dart:io';

import 'package:clock/clock.dart';

/// How long a connection may rest until it isn't trusted any more. The server
/// may have ended it without a word, or the line has changed, or the computer
/// was asleep: what is asked over it then gets silence.
const Duration trustedRest = Duration(minutes: 1);

/// The client for a row of requests: another one after a [trustedRest] without
/// any.
///
/// A client ends its idle connections by itself, but it counts by a clock that
/// stands still while a computer sleeps. This goes by the time of day.
final class FreshClient {
  FreshClient(this._make);

  final HttpClient Function() _make;
  HttpClient? _client;
  DateTime? _asked;

  /// Those that came before. What still comes over them goes on, and one that is
  /// about to follow a redirect can't when it is closed.
  final List<HttpClient> _former = [];
  static const int _mostFormer = 4;

  /// The one for the next request.
  HttpClient get now {
    final at = clock.now();
    if (_asked case final last? when at.difference(last).abs() >= trustedRest) {
      letGo();
    }
    _asked = at;
    return _client ??= _make();
  }

  /// The next request gets another one.
  void letGo() {
    _former.addAll([?_client]);
    _client = null;
    while (_former.length > _mostFormer) {
      _former.removeAt(0).close();
    }
  }

  /// Ends all connections.
  void close() {
    for (final client in [..._former, ?_client]) {
      client.close(force: true);
    }
    _former.clear();
    _client = null;
  }
}
