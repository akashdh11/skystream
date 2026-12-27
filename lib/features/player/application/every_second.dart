/// The seconds that a waiting page counts.
library;

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'every_second.g.dart';

/// Moves on once a second for as long as somebody watches it. What the seconds
/// are counted from is the watcher's: this only has it look again.
@riverpod
class EverySecond extends _$EverySecond {
  @override
  int build() {
    final timer = Timer.periodic(const Duration(seconds: 1), (_) => state++);
    ref.onDispose(timer.cancel);
    return 0;
  }
}
