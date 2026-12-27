import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'system_sleep.dart';

/// Windows says it to whoever has registered. On a laptop with modern standby,
/// which never sleeps deeply, it says it to nobody else.
final class WindowsSleep implements SystemSleep {
  WindowsSleep({
    required Future<void> Function() onSleep,
    required void Function(String line) log,
    this._calls = const PowerCalls(),
  }) : _onSleep = Zone.current.bindCallback(onSleep),
       _log = Zone.current.bindUnaryCallback(log);

  final Future<void> Function() _onSleep;
  final void Function(String line) _log;
  final PowerCalls _calls;

  /// `PBT_APMSUSPEND`. The others say that it wakes.
  static const _sleeps = 4;

  void Function()? _stop;

  @override
  void begin() {
    if (_stop != null) return;
    try {
      _stop = _calls.listen((type) {
        // Windows doesn't wait for this isolate. It takes far longer to fall
        // asleep than mpv to pause.
        if (_stop != null && type == _sleeps) unawaited(_onSleep());
      });
    } on Object catch (error) {
      _stop = () {};
      _log('Nobody says when Windows goes to sleep: $error');
    }
  }

  @override
  void end() {
    _stop?.call();
    _stop = null;
  }
}

/// What Windows is asked for it. Tests make their own.
class PowerCalls {
  const PowerCalls();

  static final Set<void Function(int type)> _listeners = {};
  static bool _isRegistered = false;

  /// Calls [onChange] with each `PBT_…` until the function it returns is called.
  void Function() listen(void Function(int type) onChange) {
    if (!_isRegistered) _register();
    _isRegistered = true;
    _listeners.add(onChange);
    return () => _listeners.remove(onChange);
  }

  /// Once, and for as long as the app runs: Windows doesn't promise that no call
  /// is on its way when it has taken a registration back, and a call to a function
  /// that is gone ends the app.
  static void _register() {
    // It is called on a thread of Windows' own. The listener has no result to
    // give; Windows asks for none that would change anything.
    final callback = NativeCallable<_OnPower>.listener((
      Pointer<Void> _,
      int type,
      Pointer<Void> _,
    ) {
      for (final listener in [..._listeners]) {
        listener(type);
      }
    })..keepIsolateAlive = false;
    final subscription = calloc<_Subscription>()
      ..ref.callback = callback.nativeFunction;
    final handle = calloc<Pointer<Void>>();
    final error = _registerNotification(
      _deviceNotifyCallback,
      subscription,
      handle,
    );
    calloc.free(handle);
    if (error == 0) return;
    callback.close();
    calloc.free(subscription);
    throw StateError('PowerRegisterSuspendResumeNotification: $error');
  }

  static const _deviceNotifyCallback = 2;
}

/// `DEVICE_NOTIFY_CALLBACK_ROUTINE`.
typedef _OnPower = Void Function(
  Pointer<Void> context,
  Uint32 type,
  Pointer<Void> setting,
);

/// `DEVICE_NOTIFY_SUBSCRIBE_PARAMETERS`.
final class _Subscription extends Struct {
  external Pointer<NativeFunction<_OnPower>> callback;
  external Pointer<Void> context;
}

final _registerNotification = DynamicLibrary.open('powrprof.dll')
    .lookupFunction<
      Uint32 Function(Uint32, Pointer<_Subscription>, Pointer<Pointer<Void>>),
      int Function(int, Pointer<_Subscription>, Pointer<Pointer<Void>>)
    >('PowerRegisterSuspendResumeNotification');
