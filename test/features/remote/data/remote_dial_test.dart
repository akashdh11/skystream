// A code picture names every address of a TV or a computer: the phone calls them
// all, and takes the first that answers.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/data/remote_dial.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';

/// Each address answers when the test says so.
final class _Dial implements RemoteDial {
  final Map<String, Completer<RemoteWire?>> calls = {};
  final Set<Duration> patience = {};

  @override
  Future<RemoteWire?> wire(
    String address,
    int port, {
    Duration within = const Duration(seconds: 3),
  }) {
    patience.add(within);
    return (calls[address] = Completer()).future;
  }
}

void main() {
  late ServerSocket server;
  final others = <Socket>[];

  setUp(() async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(others.add);
  });
  tearDown(() async {
    for (final other in others) {
      other.destroy();
    }
    others.clear();
    await server.close();
  });

  Future<RemoteWire> wire() async =>
      (await const HomeDial(takesOwn: true).wire('127.0.0.1', server.port))!;

  test('the first that answers is taken, and a later one let go of', () async {
    final dial = _Dial();
    final first = dialFirst(dial, {'10.0.0.1', '10.0.0.2', '10.0.0.3'}, 1);
    expect(dial.calls.keys, ['10.0.0.1', '10.0.0.2', '10.0.0.3']);
    expect(dial.patience, {kFirstPatience});
    final (good, late) = (await wire(), await wire());
    dial.calls['10.0.0.1']!.complete(null);
    dial.calls['10.0.0.2']!.complete(good);
    expect(await first, ('10.0.0.2', good));
    dial.calls['10.0.0.3']!.complete(late);
    expect(await late.next(), isNull, reason: 'closed');
    good.close();
  });

  test('where none answers there is none', () async {
    final dial = _Dial();
    final first = dialFirst(dial, {'10.0.0.1', '10.0.0.2'}, 1);
    dial.calls['10.0.0.2']!.complete(null);
    dial.calls['10.0.0.1']!.complete(null);
    final (_, wire) = await first;
    expect(wire, isNull);
  });
}
