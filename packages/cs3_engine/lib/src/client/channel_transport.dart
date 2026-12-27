part of 'cs3_client.dart';

/// Android and iOS: the native plugin hosts the engine, and the worker calls it
/// over the `cs3_engine` channel, through [BackgroundIsolateBinaryMessenger].
/// The plugin answers from the engine's thread, so neither the reply's encoding
/// nor its decoding runs on the merged platform and UI thread. Events reach the
/// root isolate's handler instead ([eventsOnChannel]).
final class _ChannelTransport implements Cs3Transport {
  _ChannelTransport(this._dataDir);

  static const _channel = MethodChannel('cs3_engine');
  final String _dataDir;
  final _ended = Completer<String>();

  @override
  Future<Map<String, dynamic>> send(int id, String request) async {
    if (_ended.isCompleted) throw StateError(await _ended.future);
    // iOS starts its VM with dataDir, on the first call; Android reads only the
    // request.
    final response = await _channel.invokeMethod<String>('call', {
      'dataDir': _dataDir,
      'request': request,
    });
    return jsonDecode(
      response ?? (throw StateError('the engine answered nothing')),
    ) as Map<String, dynamic>;
  }

  @override
  Stream<String> get events => const Stream.empty();

  @override
  bool get eventsOnChannel => true;

  @override
  int? get pid => null;

  @override
  Future<String> get ended => _ended.future;

  @override
  Future<void> close() async {
    if (!_ended.isCompleted) _ended.complete(Cs3Client._closedReason);
  }
}
