import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:flutter_test/flutter_test.dart';

class _Runtime implements ExtensionRuntime {
  _Runtime(
    this.name, {
    this.throwOnPressure = false,
    this.throwOnClose = false,
    this._journal,
  });

  @override
  final String name;
  final bool throwOnPressure;
  final bool throwOnClose;
  final List<String>? _journal;

  final pressures = <MemoryPressureLevel>[];
  final events = <String>[];
  var closed = false;

  @override
  void onMemoryPressure(MemoryPressureLevel level) {
    _journal?.add('$name:pressure');
    if (throwOnPressure) throw StateError('pressure failed');
    pressures.add(level);
  }

  @override
  void pause() {
    _journal?.add('$name:pause');
    events.add('pause');
  }

  @override
  void resume() {
    _journal?.add('$name:resume');
    events.add('resume');
  }

  @override
  Future<void> close() async {
    _journal?.add('$name:close');
    if (throwOnClose) throw StateError('close failed');
    closed = true;
  }
}

void main() {
  test('a failure line holds the host of an address, not its key', () {
    final lines = <String>[];
    final hub = RuntimeHub(log: (l, {warning = false}) => lines.add(l));
    hub.add(_ThrowingRuntime('https://addon.invalid/realdebrid=KEY123/x'));
    hub.onMemoryPressure(MemoryPressureLevel.critical);
    expect(lines.single, contains('https://addon.invalid/…'));
    expect(lines.single, isNot(contains('KEY123')));
  });

  test('a runtime whose pause throws, added while paused, is logged and '
      'does not throw out of add', () {
    final lines = <String>[];
    final hub = RuntimeHub(log: (l, {warning = false}) => lines.add(l));
    hub.pause();
    expect(() => hub.add(_ThrowingPause()), returnsNormally);
    expect(lines.single, contains('pause'));
  });

  test('pause, resume and pressure reach every runtime, in the order they '
      'were added', () {
    final journal = <String>[];
    final hub = RuntimeHub();
    final a = _Runtime('a', journal: journal);
    final b = _Runtime('b', journal: journal);
    hub
      ..add(a)
      ..add(b);

    hub.pause();
    hub.resume();
    hub.onMemoryPressure(MemoryPressureLevel.background);

    expect(journal, [
      'a:pause',
      'b:pause',
      'a:resume',
      'b:resume',
      'a:pressure',
      'b:pressure',
    ]);
    expect(a.pressures, [MemoryPressureLevel.background]);
    expect(hub.runtimes, [a, b]);
  });

  test(
    'a runtime that throws is logged by name, and the others still hear',
    () {
      final lines = <String>[];
      final hub = RuntimeHub(log: (l, {warning = false}) => lines.add(l));
      final bad = _Runtime('bad', throwOnPressure: true);
      final good = _Runtime('good');
      hub
        ..add(bad)
        ..add(good);
      hub.onMemoryPressure(MemoryPressureLevel.critical);
      expect(good.pressures, [MemoryPressureLevel.critical]);
      expect(lines.single, contains('bad'));
    },
  );

  test('a failure is logged as a warning', () {
    final warnings = <bool>[];
    final hub = RuntimeHub(
      log: (l, {warning = false}) => warnings.add(warning),
    );
    hub.add(_Runtime('bad', throwOnPressure: true));
    hub.onMemoryPressure(MemoryPressureLevel.critical);
    expect(warnings, [true]);
  });

  test('a runtime added while paused is paused at once', () {
    final hub = RuntimeHub();
    final early = _Runtime('early');
    hub.add(early);
    hub.pause();

    final late = _Runtime('late');
    hub.add(late);
    expect(late.events, ['pause']);

    hub.resume();
    final afterResume = _Runtime('afterResume');
    hub.add(afterResume);
    expect(late.events, ['pause', 'resume']);
    expect(afterResume.events, isEmpty);
  });

  test('adding a runtime twice does nothing; removing an absent one too', () {
    final hub = RuntimeHub();
    final a = _Runtime('a');
    hub
      ..add(a)
      ..add(a);
    expect(hub.runtimes, [a]);

    hub.remove(_Runtime('other'));
    expect(hub.runtimes, [a]);
    hub.remove(a);
    expect(hub.runtimes, isEmpty);
  });

  test('pause and resume log a throwing runtime and go on', () {
    final lines = <String>[];
    final hub = RuntimeHub(log: (l, {warning = false}) => lines.add(l));
    final good = _Runtime('good');
    hub
      ..add(_ThrowingPause())
      ..add(good);
    hub.pause();
    hub.resume();
    expect(good.events, ['pause', 'resume']);
    expect(lines, hasLength(2));
    expect(lines, everyElement(contains('thrower')));
  });

  test('close closes every runtime, even after one fails, and empties the '
      'hub', () async {
    final lines = <String>[];
    final hub = RuntimeHub(log: (l, {warning = false}) => lines.add(l));
    final bad = _Runtime('bad', throwOnClose: true);
    final good = _Runtime('good');
    hub
      ..add(bad)
      ..add(good);

    await hub.close();

    expect(good.closed, isTrue);
    expect(lines.single, contains('bad'));
    expect(hub.runtimes, isEmpty);
  });
  test('a logger that throws does not stop the fan-out or the close', () async {
    final hub = RuntimeHub(
      log: (l, {warning = false}) => throw StateError('logger broke'),
    );
    final bad = _Runtime('bad', throwOnPressure: true, throwOnClose: true);
    final good = _Runtime('good');
    hub
      ..add(_ThrowingPause())
      ..add(bad)
      ..add(good);

    hub.pause();
    hub.resume();
    hub.onMemoryPressure(MemoryPressureLevel.critical);
    expect(good.events, ['pause', 'resume']);
    expect(good.pressures, [MemoryPressureLevel.critical]);

    await hub.close();
    expect(good.closed, isTrue);
  });

  test('a logged failure carries the first frame of its stack', () {
    final lines = <String>[];
    final hub = RuntimeHub(log: (l, {warning = false}) => lines.add(l));
    hub.add(_Runtime('bad', throwOnPressure: true));
    hub.onMemoryPressure(MemoryPressureLevel.critical);
    expect(lines.single, contains('bad'));
    expect(lines.single, contains('runtime_hub_test.dart'));
  });

  test('a runtime added from inside pause is paused once, and the fan-out '
      'finishes', () {
    final hub = RuntimeHub();
    final added = _Runtime('added');
    final after = _Runtime('after');
    hub
      ..add(_Adder(hub, added))
      ..add(after);

    hub.pause();

    expect(added.events, ['pause']);
    expect(after.events, ['pause']);
    expect(hub.runtimes, hasLength(3));
  });

  test('a runtime removed from inside onMemoryPressure still hears the '
      'signal in progress, and none after', () {
    final hub = RuntimeHub();
    final victim = _Runtime('victim');
    hub
      ..add(_Remover(hub, victim))
      ..add(victim);

    hub.onMemoryPressure(MemoryPressureLevel.background);
    expect(victim.pressures, [MemoryPressureLevel.background]);

    hub.onMemoryPressure(MemoryPressureLevel.critical);
    expect(victim.pressures, [MemoryPressureLevel.background]);
  });

  test(
    'close while paused, then add: the new runtime is paused at once',
    () async {
      final hub = RuntimeHub();
      hub.add(_Runtime('old'));
      hub.pause();
      await hub.close();

      final fresh = _Runtime('fresh');
      hub.add(fresh);
      expect(fresh.events, ['pause']);
      expect(hub.runtimes, [fresh]);
    },
  );
}

class _Adder extends _Runtime {
  _Adder(this.hub, this.other) : super('adder');
  final RuntimeHub hub;
  final ExtensionRuntime other;
  @override
  void pause() {
    super.pause();
    hub.add(other);
  }
}

class _Remover extends _Runtime {
  _Remover(this.hub, this.victim) : super('remover');
  final RuntimeHub hub;
  final ExtensionRuntime victim;
  @override
  void onMemoryPressure(MemoryPressureLevel level) {
    super.onMemoryPressure(level);
    hub.remove(victim);
  }
}

class _ThrowingPause implements ExtensionRuntime {
  @override
  String get name => 'thrower';
  @override
  void onMemoryPressure(MemoryPressureLevel level) {}
  @override
  void pause() => throw StateError('no');
  @override
  void resume() => throw StateError('no');
  @override
  Future<void> close() async {}
}

class _ThrowingRuntime extends _Runtime {
  _ThrowingRuntime(this.text) : super('thrower');
  final String text;
  @override
  void onMemoryPressure(MemoryPressureLevel level) => throw StateError(text);
}
