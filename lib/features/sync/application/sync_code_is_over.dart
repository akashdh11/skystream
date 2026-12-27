import 'dart:async' show Timer;

import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sync_code_is_over.g.dart';

/// Whether a code that is good [until] then has run out. It looks at the clock
/// again and again: a timer stands still in a device that sleeps.
@riverpod
class SyncCodeIsOver extends _$SyncCodeIsOver {
  @override
  bool build(DateTime until) {
    final timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (clock.now().isBefore(until)) return;
      timer.cancel();
      state = true;
    });
    ref.onDispose(timer.cancel);
    return false;
  }
}
