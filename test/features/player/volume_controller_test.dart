import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/volume_controller.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/volume_routing.dart';

import 'support/fake_system_volume.dart';

/// How the volume is set, and what it is.
void main() {
  /// Every level the engine was told, in percent.
  late List<int> engine;

  /// Every level the system's own controls brought about, as told on.
  late List<int> told;
  late FakeSystemVolume system;
  late int systemsMade;

  setUp(() {
    engine = <int>[];
    told = <int>[];
    system = FakeSystemVolume();
    systemsMade = 0;
  });

  /// The volume of a [form], where the engine reports [reported].
  VolumeController volumeOn(
    PlayerFormFactor Function() form, {
    int reported = 100,
    int maximum = 200,
  }) {
    late final VolumeController volume;
    volume = VolumeController(
      routing: () => VolumeRouting.of(form(), systemFixed: volume.systemFixed),
      maxVolume: () => maximum,
      engineVolume: () => reported,
      setEngineVolume: (percent) async => engine.add(percent),
      systemFactory: () {
        systemsMade++;
        return system;
      },
      onSystemChange: told.add,
    );
    return volume;
  }

  PlayerFormFactor tv() => PlayerFormFactor.tv;
  PlayerFormFactor desktop() => PlayerFormFactor.desktop;
  PlayerFormFactor phone() => PlayerFormFactor.phone;

  /// A phone's volume once its system has answered.
  Future<VolumeController> phoneVolume() async {
    final volume = volumeOn(phone)..watchSystem();
    addTearDown(volume.dispose);
    await pumpEventQueue();
    return volume;
  }

  test('a television never goes under 100 % and stops at the maximum', () {
    final volume = volumeOn(tv);
    expect(volume.step(-25), 100);
    expect(
      [for (var i = 0; i < 5; i++) volume.step(25)],
      [125, 150, 175, 200, 200],
    );
    expect(engine, [100, 125, 150, 175, 200, 200]);
  });

  test('a television has no mute: M ends a boost', () {
    final volume = volumeOn(tv)..set(150);
    expect(volume.toggleMute(), 100);
    expect(volume.toggleMute(), 100);
  });

  test('a maximum of 110 is the most', () {
    expect(volumeOn(desktop, maximum: 110).set(200), 110);
    expect(engine, [110]);
  });

  test('mute remembers the last level that was not silence', () {
    final volume = volumeOn(desktop);
    expect(volume.step(5), 105);
    expect(volume.toggleMute(), 0);
    expect(volume.toggleMute(), 105);
    expect(engine, [105, 0, 105]);
  });

  test('mute remembers a level it never set, and ends a silence it did not '
      'make at 100', () {
    final loud = volumeOn(desktop, reported: 60);
    expect(loud.toggleMute(), 0);
    expect(loud.toggleMute(), 60);
    expect(volumeOn(desktop, reported: 0).toggleMute(), 100);
  });

  test('steps down to silence, and unmutes to the last level before it', () {
    final volume = volumeOn(desktop, reported: 10);
    expect([volume.step(-5), volume.step(-5), volume.step(-5)], [5, 0, 0]);
    expect(volume.toggleMute(), 5);
  });

  test('a step counts from the level last asked for, not from what the engine '
      'has reported so far', () {
    final volume = volumeOn(desktop);
    expect(volume.level, 100);
    expect([for (var i = 0; i < 3; i++) volume.step(5)], [105, 110, 115]);
    expect(volume.level, 115);
  });

  test('only a phone ever asks for the system volume, and once', () async {
    // The device profile lands a frame or two in.
    var form = PlayerFormFactor.unknown;
    final volume = volumeOn(() => form)..watchSystem();
    addTearDown(volume.dispose);
    expect(systemsMade, 0);
    form = PlayerFormFactor.phone;
    volume
      ..watchSystem()
      ..watchSystem();
    expect(systemsMade, 1);
    await pumpEventQueue();
    expect(system.shown, [true]);
    expect(system.reads, 1);

    volumeOn(desktop).watchSystem();
    volumeOn(tv).watchSystem();
    expect(systemsMade, 1);
  });

  test(
    'a phone moves the system up to 100 % and the engine above it',
    () async {
      system.level = 0.5;
      final volume = await phoneVolume();
      expect(volume.level, 50);
      expect(volume.step(5), 55);
      expect((engine.last, system.writes.last), (100, 0.55));
      expect(volume.set(120), 120);
      expect((engine.last, system.writes.last), (120, 1.0));
      expect(volume.toggleMute(), 0);
      expect((engine.last, system.writes.last), (100, 0.0));
      expect(volume.toggleMute(), 120);
      expect((engine.last, system.writes.last), (120, 1.0));
    },
  );

  test('the rocker moves the level, and nothing is sent back', () async {
    final volume = await phoneVolume();
    system.rocker(0.3);
    await pumpEventQueue();
    expect(told, [30]);
    expect(volume.level, 30);
    expect(engine, isEmpty);
    expect(system.writes, isEmpty);
    expect(volume.step(5), 35);
  });

  test(
    'a level of ours that the system says back sets nothing again',
    () async {
      final volume = await phoneVolume();
      volume.set(50);
      system.rocker(0.5);
      await pumpEventQueue();
      expect(volume.level, 50);
      expect(system.writes, [0.5]);
      expect(engine, [100]);
    },
  );

  test('a phone whose volume is fixed keeps a gain of its own', () async {
    system.fixed = true;
    final volume = await phoneVolume();
    expect(volume.set(50), 50);
    expect(engine, [50]);
    expect(system.writes, isEmpty);
    expect(volume.level, 50);
  });

  test('the system is read again when asked, and an answer nobody wants any '
      'more is dropped', () async {
    final volume = await phoneVolume();
    system.level = 0.4;
    await volume.readSystem();
    expect(volume.level, 40);
    system.level = 0.7;
    await volume.readSystem(stillWanted: () => false);
    expect(volume.level, 40);
    expect(told, isEmpty);
  });

  test('its end tells the system that the player has gone, and nothing that '
      'comes after it counts', () async {
    final volume = volumeOn(phone)..watchSystem();
    final before = volume.level;
    // The first answers are still on their way.
    system.level = 0.2;
    volume.dispose();
    await pumpEventQueue();
    expect(system.shown, [true, false]);
    expect(system.disposed, isTrue);
    expect(volume.level, before);
    expect(told, isEmpty);
  });
}
