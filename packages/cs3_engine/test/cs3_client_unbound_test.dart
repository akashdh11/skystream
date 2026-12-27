import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// An engine whose events come over the `cs3_engine` channel, as Android's and
/// iOS's do: the root isolate then sets the channel's handler.
final class _ChannelEngine implements Cs3Transport {
  @override
  Future<Map<String, dynamic>> send(int id, String request) async => {
    'id': id,
    'result': true,
  };

  @override
  Stream<String> get events => const Stream.empty();

  @override
  bool get eventsOnChannel => true;

  @override
  int? get pid => null;

  @override
  Future<String> get ended => Completer<String>().future;

  @override
  Future<void> close() async {}
}

Future<Cs3Transport> _channelEngine(
  String _,
  String? _,
  List<String> _,
) async => _ChannelEngine();

/// Fails if [start] hangs; else what it threw.
Future<Object> _failure(Future<Object> start) async {
  try {
    await start.timeout(const Duration(seconds: 10));
  } on TimeoutException {
    fail('start hung');
  } catch (error) {
    return error;
  }
  fail('start succeeded');
}

// No binding: `flutter test` sets one up only for tests that ask for it.
void main() {
  setUp(() => Cs3Client.transportFactory = _channelEngine);
  tearDown(() => Cs3Client.transportFactory = null);

  test("with no binding yet, start fails with the handler's error, and never "
      'hangs', () async {
    final handlerError = isA<AssertionError>().having(
      (e) => '$e',
      'message',
      contains('setMethodCallHandler'),
    );
    expect(await _failure(Cs3Client.start(dataDir: '/data/cs3')), handlerError);
    // A second start fails the same way, and never hangs: the first left no
    // client registered, so this one tries the handler again.
    expect(await _failure(Cs3Client.start(dataDir: '/data/cs3')), handlerError);
  });
}
