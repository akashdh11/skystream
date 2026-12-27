import 'dart:async';
import 'dart:io';

/// One try to connect. It can be given up at any time, and leaves no socket open
/// then.
final class ConnectTry {
  /// The try that [starting] begins.
  ConnectTry(Future<ConnectionTask<Socket>> starting) {
    socket = starting.then((task) {
      _task = task;
      if (_isGivenUp) _end(task);
      return task.socket;
    });
  }

  /// The connection, once it is there.
  late final Future<Socket> socket;
  ConnectionTask<Socket>? _task;
  bool _isGivenUp = false;

  /// Ends the try. A socket that still comes of it is closed.
  void giveUp() {
    if (_isGivenUp) return;
    _isGivenUp = true;
    final task = _task;
    if (task != null) _end(task);
  }

  static void _end(ConnectionTask<Socket> task) {
    // Cancelling does nothing to a socket that has connected already.
    task.socket.then((socket) => socket.destroy(), onError: (_) {});
    task.cancel();
  }
}
