import 'dart:async' show Completer;

import 'package:flutter/foundation.dart' show TargetPlatform, ValueNotifier;
import 'package:flutter/painting.dart'
    show ImageInfo, OneFrameImageStreamCompleter;
import 'package:flutter/services.dart'
    show ByteData, JSONMessageCodec, MethodCall, StandardMethodCodec;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart';
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../../app/support/lifecycle_walk.dart';
import '../../support/test_logging.dart';

void main() {
  testWidgets(
    'a warning in the foreground reaches every handler once, in order, as critical',
    (tester) async {
      final bus = MemoryPressureBus(
        platform: TargetPlatform.iOS,
        foreground: ValueNotifier(true),
      );
      addTearDown(bus.dispose);
      final seen = <String>[];
      bus.register((l) => seen.add('a:${l.name}'));
      bus.register((l) => seen.add('b:${l.name}'));
      tester.binding.handleMemoryPressure();
      expect(seen, ['a:critical', 'b:critical']);
      expect(bus.warnings, 1);
    },
  );
  testWidgets('a warning in the background is a background trim', (
    tester,
  ) async {
    final bus = MemoryPressureBus(
      platform: TargetPlatform.iOS,
      foreground: ValueNotifier(false),
    );
    addTearDown(bus.dispose);
    MemoryPressureLevel? seen;
    bus.register((l) => seen = l);
    tester.binding.handleMemoryPressure();
    expect(seen, MemoryPressureLevel.background);
  });
  testLogging(
    'a handler that throws does not stop the others, and unregistering stops delivery',
    (tester) async {
      final bus = MemoryPressureBus(
        platform: TargetPlatform.iOS,
        foreground: ValueNotifier(true),
      );
      addTearDown(bus.dispose);
      var later = 0;
      bus.register((_) => throw StateError('handler'));
      final unregister = bus.register((_) => later++);
      tester.binding.handleMemoryPressure();
      unregister();
      tester.binding.handleMemoryPressure();
      expect(later, 1);
    },
  );

  // Beyond the three above. Each test pins a clause of the brief that they
  // leave unchecked, or a choice made where the brief is silent.
  group('the level', () {
    testWidgets('is read when each warning arrives', (tester) async {
      final foreground = ValueNotifier(true);
      addTearDown(foreground.dispose);
      final bus = MemoryPressureBus(
        platform: TargetPlatform.iOS,
        foreground: foreground,
      );
      addTearDown(bus.dispose);
      final seen = <MemoryPressureLevel>[];
      bus.register(seen.add);
      tester.binding.handleMemoryPressure();
      foreground.value = false;
      tester.binding.handleMemoryPressure();
      foreground.value = true;
      tester.binding.handleMemoryPressure();
      expect(seen, [
        MemoryPressureLevel.critical,
        MemoryPressureLevel.background,
        MemoryPressureLevel.critical,
      ]);
    });
    testWidgets(
      'follows the lifecycle controller through the provider: in front, '
      'inactive included, is critical, and out of sight is a background trim',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final seen = <MemoryPressureLevel>[];
        container.read(memoryPressureBusProvider).register(seen.add);
        void warn(List<AppLifecycleState> steps) {
          walk(tester, steps);
          tester.binding.handleMemoryPressure();
        }

        // In front: no state has been reported yet, or the app is resumed.
        warn([]);
        warn([AppLifecycleState.inactive]);
        warn([AppLifecycleState.hidden]);
        warn([AppLifecycleState.paused]);
        warn([AppLifecycleState.hidden, AppLifecycleState.inactive]);
        warn([AppLifecycleState.resumed]);
        expect(seen, [
          MemoryPressureLevel.critical,
          MemoryPressureLevel.critical,
          MemoryPressureLevel.background,
          MemoryPressureLevel.background,
          MemoryPressureLevel.critical,
          MemoryPressureLevel.critical,
        ]);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  });

  group('the handlers', () {
    testWidgets(
      'are told in the order they registered, whatever was unregistered or '
      'added meanwhile',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        final seen = <String>[];
        bus.register((_) => seen.add('a'));
        final unregisterB = bus.register((_) => seen.add('b'));
        bus.register((_) => seen.add('c'));
        unregisterB();
        bus.register((_) => seen.add('d'));
        tester.binding.handleMemoryPressure();
        expect(seen, ['a', 'c', 'd']);
      },
    );
    testLogging(
      'that throw are logged with the error and the level, and every other '
      'handler is still told',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(false),
        );
        addTearDown(bus.dispose);
        final seen = <String>[];
        final first = StateError('first');
        final second = ArgumentError('second');
        bus.register((l) => seen.add('a:${l.name}'));
        bus.register((_) => throw first);
        bus.register((l) => seen.add('b:${l.name}'));
        bus.register((_) => throw second);
        bus.register((l) => seen.add('c:${l.name}'));
        tester.binding.handleMemoryPressure();
        expect(seen, ['a:background', 'b:background', 'c:background']);
        final logged = loggedData(talker_api.LogLevel.error);
        expect(
          [for (final data in logged) data.message],
          [
            'A memory-pressure handler failed at level background',
            'A memory-pressure handler failed at level background',
          ],
        );
        expect(
          [for (final data in logged) data.exception],
          ['$first', '$second'],
        );
        expect(
          [for (final data in logged) data.stackTrace != null],
          [true, true],
        );
        // The warning was counted, whatever its handlers did.
        expect(bus.warnings, 1);
      },
    );
    testWidgets(
      'that are registered twice are told twice, and each unregister ends only '
      'its own registration',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        var told = 0;
        void handler(MemoryPressureLevel _) => told++;
        final first = bus.register(handler);
        bus.register(handler);
        tester.binding.handleMemoryPressure();
        expect(told, 2);
        first();
        // Again: it ends nothing more, and not the other registration.
        first();
        tester.binding.handleMemoryPressure();
        expect(told, 3);
      },
    );
    testWidgets('that an earlier one unregisters meanwhile are not told', (
      tester,
    ) async {
      final bus = MemoryPressureBus(
        platform: TargetPlatform.iOS,
        foreground: ValueNotifier(true),
      );
      addTearDown(bus.dispose);
      var later = 0;
      late void Function() unregisterLater;
      bus.register((_) => unregisterLater());
      unregisterLater = bus.register((_) => later++);
      tester.binding.handleMemoryPressure();
      expect(later, 0);
    });
    testWidgets(
      'that are registered while a warning is delivered are first told of the '
      'next one',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        var added = 0;
        var registered = false;
        bus.register((_) {
          if (registered) return;
          registered = true;
          bus.register((_) => added++);
        });
        tester.binding.handleMemoryPressure();
        expect(added, 0);
        tester.binding.handleMemoryPressure();
        expect(added, 1);
      },
    );
    testWidgets('may unregister themselves while they are told', (
      tester,
    ) async {
      final bus = MemoryPressureBus(
        platform: TargetPlatform.iOS,
        foreground: ValueNotifier(true),
      );
      addTearDown(bus.dispose);
      var told = 0;
      late void Function() unregister;
      unregister = bus.register((_) {
        told++;
        unregister();
      });
      tester.binding.handleMemoryPressure();
      tester.binding.handleMemoryPressure();
      expect(told, 1);
    });
  });

  group('emit', () {
    testWidgets(
      'tells every handler the level it is given, whatever the foreground says',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        final seen = <String>[];
        bus.register((l) => seen.add('a:${l.name}'));
        bus.register((l) => seen.add('b:${l.name}'));
        bus.emit(MemoryPressureLevel.background);
        bus.emit(MemoryPressureLevel.critical);
        expect(seen, [
          'a:background',
          'b:background',
          'a:critical',
          'b:critical',
        ]);
      },
    );
  });

  group('warnings', () {
    testWidgets(
      "counts the platform's warnings, at either level and with no handler "
      'registered, and not a call of emit',
      (tester) async {
        final foreground = ValueNotifier(true);
        addTearDown(foreground.dispose);
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: foreground,
        );
        addTearDown(bus.dispose);
        expect(bus.warnings, 0);
        tester.binding.handleMemoryPressure();
        foreground.value = false;
        tester.binding.handleMemoryPressure();
        tester.binding.handleMemoryPressure();
        bus.emit(MemoryPressureLevel.critical);
        expect(bus.warnings, 3);
      },
    );
  });

  group('dispose', () {
    testWidgets(
      "ends the platform's warnings and drops the handlers, and may be done again",
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        var told = 0;
        final unregister = bus.register((_) => told++);
        tester.binding.handleMemoryPressure();
        bus.dispose();
        tester.binding.handleMemoryPressure();
        bus.emit(MemoryPressureLevel.critical);
        // Neither of these has anything left to do, and neither throws.
        unregister();
        bus.dispose();
        expect([told, bus.warnings], [1, 1]);
      },
    );
    // Backlog g17.
    testWidgets(
      'a handler registered after it is kept by nobody: no emit tells it, and '
      'what register returns does nothing',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        )..dispose();
        var told = 0;
        final unregister = bus.register((_) => told++);
        bus.emit(MemoryPressureLevel.critical);
        tester.binding.handleMemoryPressure();
        unregister();
        expect(told, 0);
      },
    );
  });

  // Backlog g14: on Android the level is the system's trim level, which
  // MainActivity sends on skystream/memory_trim; the embedding's own warning
  // only counts there.
  group('on Android', () {
    testWidgets(
      'each trim reaches the handlers once, at the level the trim carries '
      'whatever the foreground says, and the embedding\'s warning adds nothing',
      (tester) async {
        final foreground = ValueNotifier(true);
        addTearDown(foreground.dispose);
        final bus = MemoryPressureBus(foreground: foreground);
        addTearDown(bus.dispose);
        final seen = <MemoryPressureLevel>[];
        bus.register(seen.add);
        // Android sends both for a trim from 10 up once a frame is on screen:
        // the embedding its bare message first, MainActivity the level after.
        Future<void> trim(int level) async {
          tester.binding.handleMemoryPressure();
          await _sendTrim(tester, level);
        }

        await trim(20); // UI_HIDDEN, though the app reads as in front here
        await trim(80); // COMPLETE
        foreground.value = false;
        await trim(15); // RUNNING_CRITICAL, though the app reads as hidden
        await trim(40); // BACKGROUND
        expect(seen, [
          MemoryPressureLevel.background,
          MemoryPressureLevel.critical,
          MemoryPressureLevel.critical,
          MemoryPressureLevel.background,
        ]);
        expect(bus.warnings, 4, reason: "the embedding's warnings still count");
      },
    );
    testWidgets('a trim below 10 is told to nobody', (tester) async {
      final bus = MemoryPressureBus(foreground: ValueNotifier(true));
      addTearDown(bus.dispose);
      var told = 0;
      bus.register((_) => told++);
      await _sendTrim(tester, 5); // RUNNING_MODERATE
      expect(told, 0);
    });
    test('the levels: 10, 15, 60 and 80 are critical, 20 and 40 background, '
        'and below 10 none', () {
      expect(
        {
          for (final level in [0, 5, 9, 10, 15, 20, 40, 60, 80])
            level: MemoryPressureBus.levelOfTrim(level),
        },
        {
          0: null,
          5: null,
          9: null,
          10: MemoryPressureLevel.critical,
          15: MemoryPressureLevel.critical,
          20: MemoryPressureLevel.background,
          40: MemoryPressureLevel.background,
          60: MemoryPressureLevel.critical,
          80: MemoryPressureLevel.critical,
        },
      );
    });
    testWidgets(
      'a bus that is disposed hears no more trims, and lets go of the channel',
      (tester) async {
        final bus = MemoryPressureBus(foreground: ValueNotifier(true));
        var told = 0;
        bus.register((_) => told++);
        bus.dispose();
        // A handler on the channel answers a trim with an envelope; with none,
        // the answer is empty.
        ByteData? reply;
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'skystream/memory_trim',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('trim', 80),
          ),
          (data) => reply = data,
        );
        expect(told, 0);
        expect(reply, isNull, reason: 'no handler holds the disposed bus');
      },
    );
    testWidgets('a call on the channel that is no trim is not one', (
      tester,
    ) async {
      final bus = MemoryPressureBus(foreground: ValueNotifier(true));
      addTearDown(bus.dispose);
      var told = 0;
      bus.register((_) => told++);
      ByteData? reply;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'skystream/memory_trim',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('somethingElse', 80),
        ),
        (data) => reply = data,
      );
      expect(told, 0);
      expect(reply, isNull, reason: 'answered as not implemented');
    });
    testWidgets('iOS keeps the foreground rule and hears no trim', (
      tester,
    ) async {
      final bus = MemoryPressureBus(
        foreground: ValueNotifier(false),
        platform: TargetPlatform.iOS,
      );
      addTearDown(bus.dispose);
      final seen = <MemoryPressureLevel>[];
      bus.register(seen.add);
      await _sendTrim(tester, 80);
      tester.binding.handleMemoryPressure();
      expect(seen, [MemoryPressureLevel.background]);
    });
  });

  // Backlog g16: the engine's own message, as it comes over the wire, and what
  // the framework has done with it before the bus hears of it.
  group("the engine's message", () {
    testWidgets(
      'reaches the handlers once, at the foreground\'s level, with the image '
      'cache already cleared',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        final key = _pendingImage(tester);
        final seen = <Object>[];
        bus.register(
          (level) => seen.add([
            level,
            tester.binding.imageCache.statusForKey(key).untracked,
          ]),
        );
        await _sendMemoryPressure(tester);
        expect(seen, [
          [MemoryPressureLevel.critical, true],
        ]);
        expect(bus.warnings, 1);
      },
    );
    testWidgets(
      'on Android only counts, with the image cache cleared, and the trim '
      'after it is told once',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.android,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        final key = _pendingImage(tester);
        final seen = <MemoryPressureLevel>[];
        bus.register(seen.add);
        await _sendMemoryPressure(tester);
        expect(seen, isEmpty);
        expect(bus.warnings, 1);
        expect(tester.binding.imageCache.statusForKey(key).untracked, isTrue);
        await _sendTrim(tester, 15); // RUNNING_CRITICAL
        expect(seen, [MemoryPressureLevel.critical]);
        expect(bus.warnings, 1, reason: 'a trim is no warning of its own');
      },
    );
  });

  group('the provider', () {
    testWidgets('gives one bus, kept for the life of its container', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final bus = container.read(memoryPressureBusProvider);
      // Nobody listens, so a provider that is not kept would go now.
      await tester.pump();
      expect(container.read(memoryPressureBusProvider.exists), isTrue);
      expect(container.read(memoryPressureBusProvider), same(bus));
    });
    testWidgets('is disposed with its container, which ends its listening', (
      tester,
    ) async {
      final container = ProviderContainer();
      final bus = container.read(memoryPressureBusProvider);
      var told = 0;
      bus.register((_) => told++);
      tester.binding.handleMemoryPressure();
      container.dispose();
      tester.binding.handleMemoryPressure();
      expect([told, bus.warnings], [1, 1]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    testWidgets('on Android takes the trims, and its container ends that too', (
      tester,
    ) async {
      final container = ProviderContainer();
      final bus = container.read(memoryPressureBusProvider);
      final seen = <MemoryPressureLevel>[];
      bus.register(seen.add);
      await _sendTrim(tester, 40);
      container.dispose();
      await _sendTrim(tester, 80);
      expect(seen, [MemoryPressureLevel.background]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  // Plan 1G's final wave, W3 (check 8): a device shows the level the bus told
  // only in the log, so each telling logs one debug line, with where it came
  // from.
  group('the debug line', () {
    testLogging(
      'on Android each trim that is told logs one line, with its trim level and '
      'the level it was told at; a trim below 10 and the bare warning log none',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.android,
          foreground: ValueNotifier(true),
        );
        addTearDown(bus.dispose);
        tester.binding.handleMemoryPressure();
        await _sendTrim(tester, 20);
        await _sendTrim(tester, 5);
        await _sendTrim(tester, 80);
        expect(loggedMessages(talker_api.LogLevel.debug), [
          'Memory pressure: background, from Android trim 20',
          'Memory pressure: critical, from Android trim 80',
        ]);
      },
    );
    testLogging(
      "elsewhere the platform's warning logs one line at the foreground's "
      'level, and a call of emit one of its own',
      (tester) async {
        final bus = MemoryPressureBus(
          platform: TargetPlatform.iOS,
          foreground: ValueNotifier(false),
        );
        addTearDown(bus.dispose);
        tester.binding.handleMemoryPressure();
        bus.emit(MemoryPressureLevel.critical);
        expect(loggedMessages(talker_api.LogLevel.debug), [
          "Memory pressure: background, from the platform's warning",
          'Memory pressure: critical, from a call of emit',
        ]);
      },
    );
  });
}

/// Sends what the engine sends for a memory warning: `{"type":
/// "memoryPressure"}` in JSON on flutter/system, through the binding's
/// messenger. The framework decodes it and handles it in its own order:
/// `rootBundle`'s cache, then the image cache, then the binding's observers.
Future<void> _sendMemoryPressure(WidgetTester tester) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/system',
      const JSONMessageCodec().encodeMessage(<String, Object?>{
        'type': 'memoryPressure',
      }),
      (_) {},
    );

/// Puts an image that is still loading into the binding's image cache, and
/// returns its key: the cache holds it until it is cleared.
Object _pendingImage(WidgetTester tester) {
  final key = Object();
  tester.binding.imageCache.putIfAbsent(
    key,
    () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
  );
  expect(tester.binding.imageCache.statusForKey(key).pending, isTrue);
  return key;
}

/// Sends what MainActivity sends for a trim of [level]: `trim` with the level,
/// on skystream/memory_trim, through the binding's messenger as the engine
/// would.
Future<void> _sendTrim(WidgetTester tester, int level) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'skystream/memory_trim',
      const StandardMethodCodec().encodeMethodCall(MethodCall('trim', level)),
      (_) {},
    );
