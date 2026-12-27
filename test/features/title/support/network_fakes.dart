// A device's network whose state the test says (plan 4B, Task 4B-6).
import 'dart:async';

import 'package:skystream/common/net/device_network.dart';

/// [DeviceNetwork], up until the test says otherwise ([say]).
final class FakeNetwork implements DeviceNetwork {
  bool _isUp = true;

  /// Holds back what [isUp] answers until the test completes it, when set.
  Completer<bool>? answer;

  /// How often the device was asked.
  int asked = 0;

  final _listens = <MultiStreamController<bool>>{};

  /// How many hear its changes.
  int get listening => _listens.length;

  /// The network comes, or goes.
  void say({required bool isUp}) {
    _isUp = isUp;
    for (final listen in [..._listens]) {
      listen.add(isUp);
    }
  }

  @override
  Future<bool> isUp() {
    asked++;
    return answer?.future ?? Future.value(_isUp);
  }

  @override
  Stream<bool> get changes => Stream.multi((listen) {
    _listens.add(listen);
    listen
      ..onCancel = (() => _listens.remove(listen))
      ..add(_isUp);
  });
}
