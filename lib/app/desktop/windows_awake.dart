import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:skystream/app/desktop/system_awake.dart';

/// Windows' own calls for power.
abstract interface class WindowsPower {
  /// A request that Windows can name to whoever asks what keeps it awake
  /// (`powercfg /requests`), and which asks for nothing yet.
  int request(String reason);

  /// Asks with [request] that the system doesn't sleep by itself. The screen
  /// isn't meant.
  void set(int request);

  void close(int request);

  /// Whether it runs on its battery, and how full that is in percent, if it
  /// says so.
  ({bool isOnBattery, int? percent}) battery();
}

/// Keeps Windows awake by a power request.
///
/// `SetThreadExecutionState` would do the same, but it has one state for each
/// thread: the player's wakelock (wakelock_plus) sets it on the same one, and
/// ours would go with it whenever a film ends. A request belongs to its handle.
final class WindowsAwake implements SystemAwake {
  WindowsAwake({@visibleForTesting WindowsPower Function()? power})
    : _open = power ?? _Kernel.new;

  final WindowsPower Function() _open;
  late final WindowsPower _power = _open();
  int? _request;

  @override
  Future<void> hold() async {
    final (:isOnBattery, :percent) = _power.battery();
    if (isOnBattery && percent != null && percent < lowestBattery) {
      return release();
    }
    // A new one each time. Nobody says whether one still counts once the computer
    // was sent to sleep and is awake again.
    final request = _power.request('Downloading');
    try {
      _power.set(request);
    } on Object {
      _power.close(request);
      rethrow;
    }
    final before = _request;
    _request = request;
    if (before != null) _power.close(before);
  }

  @override
  Future<void> release() async {
    if (_request case final request?) {
      _request = null;
      _power.close(request);
    }
  }
}

/// A call of Windows that came to nothing.
final class WindowsPowerFailed implements Exception {
  const WindowsPowerFailed();
}

final class _Kernel implements WindowsPower {
  _Kernel() : _library = DynamicLibrary.open('kernel32.dll');

  final DynamicLibrary _library;

  late final _create = _library
      .lookupFunction<
        IntPtr Function(Pointer<_Reason>),
        int Function(Pointer<_Reason>)
      >('PowerCreateRequest');
  late final _set = _library
      .lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>(
        'PowerSetRequest',
      );
  late final _close = _library
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  late final _status = _library
      .lookupFunction<
        Int32 Function(Pointer<_PowerStatus>),
        int Function(Pointer<_PowerStatus>)
      >('GetSystemPowerStatus');

  @override
  int request(String reason) => using((arena) {
    final context = arena<_Reason>();
    context.ref
      ..version = 0
      // The reason is a plain text.
      ..flags = 1
      ..text = reason.toNativeUtf16(allocator: arena);
    final request = _create(context);
    if (request == 0 || request == -1) throw const WindowsPowerFailed();
    return request;
  });

  @override
  void set(int request) {
    const systemRequired = 1;
    if (_set(request, systemRequired) == 0) throw const WindowsPowerFailed();
  }

  @override
  void close(int request) => _close(request);

  @override
  ({bool isOnBattery, int? percent}) battery() => using((arena) {
    final status = arena<_PowerStatus>();
    if (_status(status) == 0) return (isOnBattery: false, percent: null);
    final percent = status.ref.percent;
    return (
      isOnBattery: status.ref.isPluggedIn == 0,
      // 255 is what it doesn't know.
      percent: percent > 100 ? null : percent,
    );
  });
}

/// `REASON_CONTEXT`.
final class _Reason extends Struct {
  @Uint32()
  external int version;

  @Uint32()
  external int flags;

  external Pointer<Utf16> text;

  /// Another form of the reason is longer.
  @Array(2)
  external Array<Uint64> rest;
}

/// `SYSTEM_POWER_STATUS`.
final class _PowerStatus extends Struct {
  @Uint8()
  external int isPluggedIn;

  @Uint8()
  external int flag;

  @Uint8()
  external int percent;

  @Uint8()
  external int systemFlag;

  @Uint32()
  external int secondsLeft;

  @Uint32()
  external int secondsWhenFull;
}
