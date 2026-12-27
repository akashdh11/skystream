import 'dart:async';
import 'dart:ffi';

import 'package:dbus/dbus.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, visibleForTesting;
import 'package:flutter/services.dart' show EventChannel;
import 'package:flutter/widgets.dart' show AppLifecycleListener;

/// What a computer knows of the person at it and Flutter's engine doesn't pass
/// on: whether a screen reader runs, and whether they asked for less motion.
///
/// Both are false for as long as nobody has answered. A screen reader that has
/// died can leave its flag behind, so a "yes" must never take something away.
typedef SystemAccess = ({bool isReaderOn, bool wantsLessMotion});

/// The answer until there is one.
const SystemAccess nobodyAsked = (isReaderOn: false, wantsLessMotion: false);

/// One system's way to tell.
// ignore: one_member_abstracts
abstract interface class SystemAccessSource {
  /// What it says now, and again at each change. It may fail, or never answer.
  Stream<SystemAccess> watch();

  /// This computer's, or null on a phone, tablet and TV, where the engine says
  /// it all.
  static SystemAccessSource? ofThisComputer() =>
      switch (defaultTargetPlatform) {
        TargetPlatform.macOS => const MacAccess(),
        TargetPlatform.windows => WindowsAccess(),
        TargetPlatform.linux => LinuxAccess(),
        _ => null,
      };
}

/// VoiceOver, and "Reduce motion" (`macos/Runner/MainFlutterWindow.swift`).
final class MacAccess implements SystemAccessSource {
  const MacAccess();

  @visibleForTesting
  static const EventChannel channel = EventChannel('skystream/accessibility');

  @override
  Stream<SystemAccess> watch() => channel.receiveBroadcastStream().expand(
    (said) => [
      // Anything else is no answer.
      if (said case {
        'reader': final bool reader,
        'lessMotion': final bool lessMotion,
      })
        (isReaderOn: reader, wantsLessMotion: lessMotion),
    ],
  );
}

/// Windows' "Animation effects", and whether a screen reader runs.
///
/// Whoever changes the first is in another window, so it is asked again when the
/// person comes back. Narrator goes on and off with a key wherever they are, and
/// nobody tells of it. So as long as the app is in sight it is looked for every
/// few seconds. That is also behind the player's window, where the app counts as
/// `inactive`.
final class WindowsAccess implements SystemAccessSource {
  WindowsAccess({
    @visibleForTesting bool? Function()? animations,
    @visibleForTesting bool? Function()? reader,
  }) : _animations = animations ?? _WindowsSays.animations,
       _reader = reader ?? _WindowsSays.reader;

  /// Whether windows may move what they show; null when Windows doesn't say.
  final bool? Function() _animations;

  /// Whether a screen reader runs; null when Windows doesn't say.
  final bool? Function() _reader;

  @visibleForTesting
  static const Duration every = Duration(seconds: 3);

  @override
  Stream<SystemAccess> watch() {
    late final StreamController<SystemAccess> told;
    AppLifecycleListener? listener;
    Timer? looks;
    SystemAccess? last;
    void ask() {
      final animations = _animations(), reader = _reader();
      if (animations == null && reader == null) return;
      final before = last ?? nobodyAsked;
      final now = (
        isReaderOn: reader ?? before.isReaderOn,
        wantsLessMotion: animations == null
            ? before.wantsLessMotion
            : !animations,
      );
      if (now == last) return;
      told.add(last = now);
    }

    void lookOn() => looks ??= Timer.periodic(every, (_) => ask());
    void rest() {
      looks?.cancel();
      looks = null;
    }

    told = StreamController(
      onListen: () {
        listener = AppLifecycleListener(
          onResume: ask,
          onShow: () {
            ask();
            lookOn();
          },
          onHide: rest,
        );
        ask();
        lookOn();
      },
      onCancel: () {
        rest();
        listener?.dispose();
      },
    );
    return told.stream;
  }
}

/// What Windows says of it, over its own functions.
abstract final class _WindowsSays {
  static final _user = DynamicLibrary.open('user32.dll');
  static final _kernel = DynamicLibrary.open('kernel32.dll');

  static final _parameter = _user
      .lookupFunction<
        Int32 Function(Uint32, Uint32, Pointer<Void>, Uint32),
        int Function(int, int, Pointer<Void>, int)
      >('SystemParametersInfoW');

  // Leaves: so nothing of Dart's own comes between a call and its error.
  static final _openMutex = _kernel
      .lookupFunction<
        IntPtr Function(Uint32, Int32, Pointer<Utf16>),
        int Function(int, int, Pointer<Utf16>)
      >('OpenMutexW', isLeaf: true);
  static final _lastError = _kernel
      .lookupFunction<Uint32 Function(), int Function()>(
        'GetLastError',
        isLeaf: true,
      );
  static final _closeHandle = _kernel
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

  static bool? animations() {
    const getClientAreaAnimation = 0x1042;
    return _isSet(getClientAreaAnimation);
  }

  /// Narrator doesn't set the flag for screen readers, as Windows' own words on
  /// it say, but holds a mutex of this name. NVDA and JAWS set the flag. A few
  /// other programs may, and one that has died leaves it behind: what a "yes"
  /// does is harmless then ([SystemAccess]), and a "no" would leave out everyone
  /// who uses one of the two.
  static bool? reader() {
    const getScreenReader = 0x46;
    return _narratorRuns() ? true : _isSet(getScreenReader);
  }

  static bool _narratorRuns() {
    const synchronize = 0x00100000;
    const accessDenied = 5;
    // Looked up before the call, which would else no longer be the last one.
    final lastError = _lastError;
    final name = 'NarratorRunning'.toNativeUtf16();
    try {
      final mutex = _openMutex(synchronize, 0, name);
      if (mutex == 0) return lastError() == accessDenied;
      _closeHandle(mutex);
      return true;
    } finally {
      malloc.free(name);
    }
  }

  static bool? _isSet(int parameter) {
    final answer = calloc<Int32>();
    try {
      return _parameter(parameter, 0, answer.cast(), 0) != 0
          ? answer.value != 0
          : null;
    } finally {
      calloc.free(answer);
    }
  }
}

/// Whether a screen reader is on: the desktop's own switch says so, on the session
/// bus, or somebody listens like one. Less motion is told by the engine there.
///
/// Whoever starts Orca by hand doesn't touch the switch. But every reader asks
/// AT-SPI to be told which window comes to the front, and its registry says who
/// listens to what. It also drops who has gone without a word.
///
/// A desktop without either, or whose bus no longer has the switch, answers with
/// errors. Only where both fail is there no answer.
final class LinuxAccess implements SystemAccessSource {
  LinuxAccess({
    @visibleForTesting DBusClient Function() session = DBusClient.session,
    @visibleForTesting
    DBusClient Function(DBusAddress address) accessibility = DBusClient.new,
  }) : _session = session,
       _accessibility = accessibility;

  final DBusClient Function() _session;
  final DBusClient Function(DBusAddress address) _accessibility;

  static const String _status = 'org.a11y.Status';
  static const String _reader = 'ScreenReaderEnabled';
  static const String _registry = 'org.a11y.atspi.Registry';

  /// A magnifier and a keyboard on the screen follow the focus, too. Only a
  /// reader says the name of a window.
  static bool _isOfReader(String event) =>
      event.toLowerCase().replaceAll('-', '').startsWith('window:activate');

  @override
  Stream<SystemAccess> watch() {
    late final StreamController<SystemAccess> told;
    final clients = <DBusClient>[];
    final changes = <StreamSubscription<DBusSignal>>[];
    bool? isSwitchedOn;
    bool? isListening;
    bool? last;
    void say() {
      final isOn = (isSwitchedOn ?? false) || (isListening ?? false);
      if (isOn == last || told.isClosed) return;
      last = isOn;
      told.add((isReaderOn: isOn, wantsLessMotion: false));
    }

    Future<void> followSwitch(DBusRemoteObject bus) async {
      Future<void> ask() async {
        final value = await bus.getProperty(_status, _reader);
        if (value is DBusBoolean) isSwitchedOn = value.value;
        say();
      }

      // Asked first: listening on a computer without a session bus throws where
      // nobody can catch it.
      await ask();
      if (!told.hasListener) return;
      changes.add(
        bus.propertiesChanged.listen((signal) {
          if (signal.propertiesInterface != _status) return;
          if (signal.changedProperties[_reader] case DBusBoolean(
            :final value,
          )) {
            isSwitchedOn = value;
            say();
          }
        }, onError: (_) {}),
      );
      // It may have changed between the two.
      await ask();
    }

    Future<void> followListeners(DBusRemoteObject bus) async {
      final answer = await bus.callMethod(
        'org.a11y.Bus',
        'GetAddress',
        const [],
        replySignature: DBusSignature('s'),
      );
      if (!told.hasListener) return;
      final client = _accessibility(
        DBusAddress(answer.returnValues.single.asString()),
      );
      clients.add(client);
      final registry = DBusRemoteObject(
        client,
        name: _registry,
        path: DBusObjectPath('/org/a11y/atspi/registry'),
      );
      Future<void> ask() async {
        final answer = await registry.callMethod(
          _registry,
          'GetRegisteredEvents',
          const [],
        );
        isListening = answer.returnValues.single.asArray().any(
          (it) => _isOfReader(it.asStruct()[1].asString()),
        );
        say();
      }

      await ask();
      for (final name in const [
        'EventListenerRegistered',
        'EventListenerDeregistered',
      ]) {
        if (!told.hasListener) return;
        changes.add(
          DBusRemoteObjectSignalStream(
            object: registry,
            interface: _registry,
            name: name,
          ).listen((signal) {
            // Who has gone leaves without the name of what it listened to.
            final event = signal.values.elementAtOrNull(1)?.asString() ?? '';
            if (event.isEmpty || _isOfReader(event)) ask().ignore();
          }, onError: (_) {}),
        );
      }
      await ask();
    }

    told = StreamController(
      onListen: () async {
        Object? failure;
        StackTrace? trace;
        Future<bool> isFollowed(Future<void> Function() follow) async {
          try {
            await follow();
            return true;
          } on Object catch (error, stack) {
            failure ??= error;
            trace ??= stack;
            return false;
          }
        }

        final client = _session();
        clients.add(client);
        final bus = DBusRemoteObject(
          client,
          name: 'org.a11y.Bus',
          path: DBusObjectPath('/org/a11y/bus'),
        );
        final isHeard = [
          await isFollowed(() => followSwitch(bus)),
          if (told.hasListener) await isFollowed(() => followListeners(bus)),
        ];
        if (!isHeard.contains(true) && !told.isClosed) {
          told.addError(failure!, trace);
        }
      },
      onCancel: () async {
        for (final change in changes) {
          await change.cancel();
        }
        for (final client in clients) {
          await client.close();
        }
      },
    );
    return told.stream;
  }
}
