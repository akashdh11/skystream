import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/media_keys/windows_sleep.dart';

/// Windows' side, made up: it calls whoever has registered.
final class _Windows implements PowerCalls {
  _Windows({this.refuses = false});

  final bool refuses;
  final listeners = <void Function(int type)>[];

  @override
  void Function() listen(void Function(int type) onChange) {
    if (refuses) throw StateError('no');
    listeners.add(onChange);
    return () => listeners.remove(onChange);
  }

  void says(int type) {
    for (final listener in [...listeners]) {
      listener(type);
    }
  }
}

void main() {
  late int sleeps;
  late List<String> log;

  WindowsSleep sleepOf(_Windows windows) =>
      WindowsSleep(onSleep: () async => sleeps++, log: log.add, calls: windows);

  setUp(() {
    sleeps = 0;
    log = [];
  });

  test('only the word before the sleep counts, not those of waking', () {
    final windows = _Windows();
    sleepOf(windows).begin();
    windows
      ..says(4 /* PBT_APMSUSPEND */)
      ..says(0x12 /* PBT_APMRESUMEAUTOMATIC */)
      ..says(7 /* PBT_APMRESUMESUSPEND */);
    expect(sleeps, 1);
  });

  test('it listens once, and not without a film', () {
    final windows = _Windows();
    final sleep = sleepOf(windows)
      ..begin()
      ..begin();
    expect(windows.listeners, hasLength(1));
    // One that is on its way as the film goes.
    final late = windows.listeners.single;
    sleep.end();
    late(4);
    expect(sleeps, 0);
    expect(windows.listeners, isEmpty);
    sleep.begin();
    windows.says(4);
    expect(sleeps, 1);
  });

  test('where Windows refuses, a film plays as before', () {
    final sleep = sleepOf(_Windows(refuses: true))
      ..begin()
      ..begin()
      ..end();
    expect(log, hasLength(1));
    sleep.end();
  });
}
