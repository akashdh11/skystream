import 'dart:async';
import 'dart:io';

/// Asks the origin for what a test's own server hands on.
final class Fetcher {
  final _client = HttpClient();
  final _asking = <Future<void>>{};

  Future<HttpClientRequest> ask(Uri uri) {
    final asking = _client.getUrl(uri);
    final made = asking.then<void>((_) {}, onError: (_) {});
    _asking.add(made);
    unawaited(made.whenComplete(() => _asking.remove(made)));
    return asking;
  }

  /// Once its server hears nothing more. What still comes ends by itself then.
  /// Cut off, it would fail in the test's zone, as would a connection that is
  /// being made, and a test's end is in another one: Dart reports that where
  /// nobody can catch it.
  Future<void> close() async {
    await Future.wait(_asking);
    _client.close();
  }
}
