// Plan 7C, R2 and R3: what each computer says of a screen reader and of less
// motion, and what comes of no answer.
import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/system_access.dart';

import '../support/fake_window_manager.dart' show FakeWindowManager;

const SystemAccess _reader = (isReaderOn: true, wantsLessMotion: false);
const SystemAccess _lessMotion = (isReaderOn: false, wantsLessMotion: true);

/// The accessibility bus' status object, at-spi's own.
final class _Status extends DBusObject {
  _Status({this.isOn = false, this.hasProperty = true, this.address})
    : super(DBusObjectPath('/org/a11y/bus'));

  bool isOn;

  /// Where the bus of the registry is, if there is one.
  final String? address;

  /// at-spi2-core's newest source has only `IsEnabled` left.
  final bool hasProperty;

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async =>
      hasProperty &&
          interface == 'org.a11y.Status' &&
          name == 'ScreenReaderEnabled'
      ? DBusGetPropertyResponse(DBusBoolean(isOn))
      : DBusMethodErrorResponse.unknownProperty();

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async =>
      switch ((call.name, address)) {
        ('GetAddress', final address?) => DBusMethodSuccessResponse([
          DBusString(address),
        ]),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };

  Future<void> turn({required bool on}) {
    isOn = on;
    return emitPropertiesChanged(
      'org.a11y.Status',
      changedProperties: {'ScreenReaderEnabled': DBusBoolean(on)},
    );
  }
}

/// AT-SPI's registry: who listens to what.
final class _Registry extends DBusObject {
  _Registry() : super(DBusObjectPath('/org/a11y/atspi/registry'));

  static const _interface = 'org.a11y.atspi.Registry';
  final List<(String, String)> _listeners = [];

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async =>
      call.interface == _interface && call.name == 'GetRegisteredEvents'
      ? DBusMethodSuccessResponse([
          DBusArray(DBusSignature('(ss)'), [
            for (final (who, event) in _listeners)
              DBusStruct([DBusString(who), DBusString(event)]),
          ]),
        ])
      : DBusMethodErrorResponse.unknownMethod();

  /// The names as the registry writes them.
  Future<void> listen(String who, List<String> events) async {
    for (final event in events) {
      _listeners.add((who, event));
      await emitSignal(_interface, 'EventListenerRegistered', [
        DBusString(who),
        DBusString(event),
        DBusArray.string(const []),
      ]);
    }
  }

  /// It ends, or is ended: the registry notices.
  Future<void> leave(String who) {
    _listeners.removeWhere((it) => it.$1 == who);
    return emitSignal(_interface, 'EventListenerDeregistered', [
      DBusString(who),
      const DBusString(''),
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each desktop has its own, and a phone, a tablet and a TV none', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final sources = {
      for (final system in TargetPlatform.values)
        system: () {
          debugDefaultTargetPlatformOverride = system;
          return SystemAccessSource.ofThisComputer();
        }(),
    };
    expect(sources, {
      TargetPlatform.macOS: isA<MacAccess>(),
      TargetPlatform.windows: isA<WindowsAccess>(),
      TargetPlatform.linux: isA<LinuxAccess>(),
      TargetPlatform.android: isNull,
      TargetPlatform.iOS: isNull,
      TargetPlatform.fuchsia: isNull,
    });
  });

  group('macOS', () {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockStreamHandler(MacAccess.channel, null));

    test('says both, and each change', () async {
      late MockStreamHandlerEventSink mac;
      messenger.setMockStreamHandler(
        MacAccess.channel,
        MockStreamHandler.inline(
          onListen: (_, sink) =>
              (mac = sink).success({'reader': true, 'lessMotion': false}),
        ),
      );
      final heard = <SystemAccess>[];
      final sub = const MacAccess().watch().listen(heard.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(heard, [_reader]);
      mac.success({'reader': false, 'lessMotion': true});
      await pumpEventQueue();
      expect(heard, [_reader, _lessMotion]);
    });

    test('words nobody knows are no answer', () async {
      messenger.setMockStreamHandler(
        MacAccess.channel,
        MockStreamHandler.inline(
          onListen: (_, sink) => sink
            ..success('what')
            ..success({'reader': true})
            ..success({'reader': true, 'lessMotion': false}),
        ),
      );
      expect(await const MacAccess().watch().first, _reader);
    });

    test('its own side speaks on the same channel, by the same names', () {
      final swift = File('macos/Runner/MainFlutterWindow.swift')
          .readAsStringSync();
      for (final word in [MacAccess.channel.name, 'reader', 'lessMotion']) {
        expect(swift, contains('"$word"'));
      }
    });
  });

  group('Windows', () {
    test('is asked at once, and again when the person is back', () async {
      var animations = true;
      final heard = <SystemAccess>[];
      await FakeWindowManager.say(AppLifecycleState.resumed);
      final sub = WindowsAccess(
        animations: () => animations,
        reader: () => false,
      ).watch().listen(heard.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(heard, [nobodyAsked]);
      // In Windows' own Settings.
      await FakeWindowManager.say(AppLifecycleState.inactive);
      animations = false;
      await pumpEventQueue();
      expect(heard, hasLength(1));
      await FakeWindowManager.say(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(heard, [nobodyAsked, _lessMotion]);

      await sub.cancel();
      await FakeWindowManager.say(AppLifecycleState.inactive);
      await FakeWindowManager.say(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(heard, hasLength(2), reason: 'nobody listens any more');
    });

    test('one that does not say has not answered', () async {
      final heard = <SystemAccess>[];
      final sub = WindowsAccess(
        animations: () => null,
        reader: () => null,
      ).watch().listen(heard.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(heard, isEmpty);
    });

    test('a reader that is there counts though nothing is said of motion, and '
        'the other way round', () async {
      bool? animations, reader = true;
      final heard = <SystemAccess>[];
      await FakeWindowManager.say(AppLifecycleState.resumed);
      final sub = WindowsAccess(
        animations: () => animations,
        reader: () => reader,
      ).watch().listen(heard.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(heard, [_reader]);
      (animations, reader) = (false, null);
      await FakeWindowManager.say(AppLifecycleState.inactive);
      await FakeWindowManager.say(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(heard.skip(1), [(isReaderOn: true, wantsLessMotion: true)]);
    });

    test('a reader that begins and ends while the app is in sight is noticed '
        'within seconds, and nothing else is said', () {
      fakeAsync((time) {
        var reader = false;
        var asks = 0;
        final heard = <SystemAccess>[];
        void say(AppLifecycleState state) {
          unawaited(FakeWindowManager.say(state));
          time.flushMicrotasks();
        }

        say(AppLifecycleState.resumed);
        final sub = WindowsAccess(
          animations: () => true,
          reader: () {
            asks++;
            return reader;
          },
        ).watch().listen(heard.add);
        time.elapse(const Duration(minutes: 1));
        expect(heard, [nobodyAsked]);
        reader = true;
        time.elapse(WindowsAccess.every);
        expect(heard, [nobodyAsked, _reader]);
        // The film's window is in front, and this one behind it.
        say(AppLifecycleState.inactive);
        reader = false;
        time.elapse(WindowsAccess.every);
        expect(heard, [nobodyAsked, _reader, nobodyAsked]);

        // Out of sight nobody looks.
        say(AppLifecycleState.hidden);
        final before = asks;
        reader = true;
        time.elapse(const Duration(hours: 1));
        expect(asks, before);
        say(AppLifecycleState.inactive);
        say(AppLifecycleState.resumed);
        expect(heard.last, _reader);
        reader = false;
        time.elapse(WindowsAccess.every);
        expect(heard.last, nobodyAsked);

        unawaited(sub.cancel());
        time.flushMicrotasks();
        expect(time.pendingTimers, isEmpty);
      });
    });
  });

  group('Linux', () {
    late Directory folder;
    late DBusServer bus;
    late DBusAddress address;
    final clients = <DBusClient>[];

    setUp(() async {
      // A socket's path may have about a hundred signs.
      folder = await Directory('/tmp').createTemp('access');
      bus = DBusServer();
      address = await bus.listenAddress(
        DBusAddress.unix(path: '${folder.path}/s'),
      );
    });
    tearDown(() async {
      for (final client in clients) {
        await client.close();
      }
      clients.clear();
      await bus.close();
      await folder.delete(recursive: true);
    });

    /// Signs in as somebody, which the package can't find out by itself on a Mac.
    DBusClient client() {
      final client = DBusClient(
        address,
        authClient: DBusAuthClient(uid: '1000'),
      );
      clients.add(client);
      return client;
    }

    Future<_Status> desktop(_Status status) async {
      final its = client();
      await its.requestName('org.a11y.Bus');
      await its.registerObject(status);
      return status;
    }

    test('says whether a reader is on, and each change', () async {
      final status = await desktop(_Status(isOn: true));
      final told = StreamIterator(LinuxAccess(session: client).watch());
      addTearDown(told.cancel);
      expect(await told.moveNext(), isTrue);
      expect(told.current, _reader);
      await status.turn(on: false);
      expect(await told.moveNext(), isTrue);
      expect(told.current, nobodyAsked);
      await status.turn(on: true);
      expect(await told.moveNext(), isTrue);
      expect(told.current, _reader);
    });

    group('hears of a reader that nobody has switched on:', () {
      const magnifier = [
        'Object:StateChanged:Focused',
        'Object:TextCaretMoved',
      ];
      const orca = [...magnifier, 'Window:Activate:', 'Window:Deactivate:'];

      Future<(_Status, _Registry)> withRegistry({
        bool hasProperty = true,
      }) async {
        final registry = _Registry();
        final its = client();
        await its.requestName('org.a11y.atspi.Registry');
        await its.registerObject(registry);
        return (
          await desktop(
            _Status(hasProperty: hasProperty, address: 'unix:path=/made/up'),
          ),
          registry,
        );
      }

      StreamIterator<SystemAccess> watch() {
        final told = StreamIterator(
          LinuxAccess(session: client, accessibility: (_) => client()).watch(),
        );
        addTearDown(told.cancel);
        return told;
      }

      test('one that starts later, and goes without a word', () async {
        final (status, registry) = await withRegistry();
        final told = watch();
        expect(await told.moveNext(), isTrue);
        expect(told.current, nobodyAsked);
        await registry.listen(':1.7', magnifier);
        await registry.listen(':1.9', orca);
        expect(await told.moveNext(), isTrue);
        expect(told.current, _reader);
        // The switch counts beside it: neither takes the other's yes away.
        await status.turn(on: true);
        await status.turn(on: false);
        await registry.leave(':1.9');
        expect(await told.moveNext(), isTrue);
        expect(told.current, nobodyAsked);
      });

      test(
        'one that is there already, on a desktop without a switch',
        () async {
          final (_, registry) = await withRegistry(hasProperty: false);
          await registry.listen(':1.9', orca);
          final told = watch();
          expect(await told.moveNext(), isTrue);
          expect(told.current, _reader);
        },
      );

      test('but not a magnifier', () async {
        final (_, registry) = await withRegistry();
        await registry.listen(':1.7', magnifier);
        final heard = <SystemAccess>[];
        final sub = LinuxAccess(
          session: client,
          accessibility: (_) => client(),
        ).watch().listen(heard.add);
        addTearDown(sub.cancel);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(heard, [nobodyAsked]);
      });
    });

    test(
      'a desktop without a session bus says once that it has no answer',
      () async {
        final failures = <Object>[];
        final sub = LinuxAccess(
          session: () =>
              DBusClient(DBusAddress.unix(path: '${folder.path}/nowhere')),
        ).watch().listen(null, onError: failures.add);
        addTearDown(sub.cancel);
        // Whatever else fails, in its own time, may not be left uncaught.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(failures, hasLength(1));
      },
    );

    test('a desktop without the bus, or without the property, fails and says '
        'nothing', () async {
      await expectLater(
        LinuxAccess(session: client).watch(),
        emitsError(isA<DBusServiceUnknownException>()),
      );
      await desktop(_Status(hasProperty: false));
      await expectLater(
        LinuxAccess(session: client).watch(),
        emitsError(isA<DBusUnknownPropertyException>()),
      );
    });
  });
}
