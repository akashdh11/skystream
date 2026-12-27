import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:skystream/app/diagnostics/exit_reason_reader.dart'
    show diagnosticsChannel;
import 'package:skystream/app/diagnostics/run_session.dart';

/// Reads the session this process runs in, or null when the system doesn't say.
///
/// - **Android:** how often the device was started, which it counts, and when
///   the app was installed last. From Android 11 on nothing: the system itself
///   says there how a run ended.
/// - **Linux:** the kernel's id of the boot, and the login by the number the
///   kernel gave it, or by the one the session manager hands on.
/// - **macOS, iOS:** the kernel's id of the boot, or else its time.
/// - **Windows:** the login's id, and the time of the boot. The login counts
///   most: with Fast Startup, shutting down doesn't end the boot.
///
/// It reads the text files of the kernel with [read], and takes [environment],
/// [channel] and [platform] from a test. It throws nothing.
Future<RunSession?> readRunSession({
  TargetPlatform? platform,
  MethodChannel channel = diagnosticsChannel,
  Future<String> Function(String path)? read,
  Map<String, String>? environment,
}) async {
  try {
    return switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.android => await _android(channel),
      TargetPlatform.linux => await _linux(
        read ?? (path) => File(path).readAsString(),
        environment ?? Platform.environment,
      ),
      TargetPlatform.macOS || TargetPlatform.iOS => _apple(),
      TargetPlatform.windows => _windows(),
      TargetPlatform.fuchsia => null,
    };
  } on Object {
    return null;
  }
}

Future<RunSession?> _android(MethodChannel channel) async {
  final said = await channel.invokeMapMethod<String, int>('runSession');
  if (said == null) return null;
  return RunSession(
    boot: said['boot']?.toString(),
    installation: said['installed']?.toString(),
  );
}

/// What the kernel says for a process that belongs to no login: the highest
/// number of 32 bits.
const String _noLogin = '4294967295';

Future<RunSession?> _linux(
  Future<String> Function(String path) read,
  Map<String, String> environment,
) async {
  Future<String?> line(String path) async {
    try {
      final text = (await read(path)).trim();
      return text.isEmpty ? null : text;
    } on FileSystemException {
      return null;
    }
  }

  final counted = await line('/proc/self/sessionid');
  return RunSession(
    boot: await line('/proc/sys/kernel/random/boot_id'),
    login: counted == null || counted == _noLogin
        ? environment['XDG_SESSION_ID']
        : counted,
  );
}

/// Calls [work] with [size] zeroed bytes, which are given back at its end.
T _withBytes<T>(
  int size, {
  required Pointer<Uint8> Function(int size) take,
  required void Function(Pointer<Uint8> bytes) give,
  required T Function(Pointer<Uint8> bytes) work,
}) {
  final bytes = take(size);
  if (bytes == nullptr) throw StateError('no memory');
  try {
    bytes.asTypedList(size).fillRange(0, size, 0);
    return work(bytes);
  } finally {
    give(bytes);
  }
}

RunSession? _apple() {
  final process = DynamicLibrary.process();
  final take = process
      .lookupFunction<
        Pointer<Uint8> Function(Size),
        Pointer<Uint8> Function(int)
      >('malloc');
  final give = process
      .lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('free');
  final sysctl = process
      .lookupFunction<
        Int Function(
          Pointer<Uint8>,
          Pointer<Uint8>,
          Pointer<Size>,
          Pointer<Void>,
          Size,
        ),
        int Function(
          Pointer<Uint8>,
          Pointer<Uint8>,
          Pointer<Size>,
          Pointer<Void>,
          int,
        )
      >('sysctlbyname');

  /// The value of [name], or null when the system doesn't tell this app.
  Uint8List? value(String name) {
    const most = 128;
    const nameAt = 8 + most;
    return _withBytes(
      nameAt + name.length + 1,
      take: take,
      give: give,
      work: (bytes) {
        final size = bytes.cast<Size>()..value = most;
        (bytes + nameAt).asTypedList(name.length).setAll(0, ascii.encode(name));
        final failed = sysctl(bytes + nameAt, bytes + 8, size, nullptr, 0) != 0;
        if (failed || size.value == 0) return null;
        return Uint8List.fromList((bytes + 8).asTypedList(size.value));
      },
    );
  }

  if (value('kern.bootsessionuuid') case final id?) {
    final end = id.indexOf(0);
    return RunSession(boot: ascii.decode(id.sublist(0, end < 0 ? null : end)));
  }
  final time = value('kern.boottime');
  if (time == null || time.length < 8) return null;
  final seconds = ByteData.sublistView(time).getInt64(0, Endian.host);
  return RunSession(
    bootedAt: DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
  );
}

RunSession? _windows() {
  final kernel = DynamicLibrary.open('kernel32.dll');
  final security = DynamicLibrary.open('advapi32.dll');
  // Zeroed memory of a fixed place.
  const fixedZeroed = 0x40;
  final alloc = kernel
      .lookupFunction<
        Pointer<Uint8> Function(Uint32, Size),
        Pointer<Uint8> Function(int, int)
      >('LocalAlloc');
  final free = kernel
      .lookupFunction<
        Pointer<Void> Function(Pointer<Uint8>),
        Pointer<Void> Function(Pointer<Uint8>)
      >('LocalFree');
  final thisProcess = kernel.lookupFunction<IntPtr Function(), int Function()>(
    'GetCurrentProcess',
  );
  final close = kernel
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  final ticks = kernel.lookupFunction<Uint64 Function(), int Function()>(
    'GetTickCount64',
  );
  final openToken = security
      .lookupFunction<
        Int32 Function(IntPtr, Uint32, Pointer<IntPtr>),
        int Function(int, int, Pointer<IntPtr>)
      >('OpenProcessToken');
  final tokenFacts = security
      .lookupFunction<
        Int32 Function(IntPtr, Int32, Pointer<Uint8>, Uint32, Pointer<Uint32>),
        int Function(int, int, Pointer<Uint8>, int, Pointer<Uint32>)
      >('GetTokenInformation');

  // TOKEN_STATISTICS has 56 bytes; its AuthenticationId, the login's, are the
  // eight after the token's own.
  const statistics = 10;
  const statisticsSize = 56;
  const loginAt = 8;
  const mayAsk = 0x8;
  final login = _withBytes(
    16 + statisticsSize,
    take: (size) => alloc(fixedZeroed, size),
    give: free,
    work: (bytes) {
      final handle = bytes.cast<IntPtr>();
      if (openToken(thisProcess(), mayAsk, handle) == 0) return null;
      try {
        final facts = bytes + 16;
        final said = tokenFacts(
          handle.value,
          statistics,
          facts,
          statisticsSize,
          (bytes + 8).cast<Uint32>(),
        );
        if (said == 0) return null;
        return (facts + loginAt).cast<Uint64>().value.toRadixString(16);
      } finally {
        close(handle.value);
      }
    },
  );
  return RunSession(
    bootedAt: DateTime.now().toUtc().subtract(Duration(milliseconds: ticks())),
    login: login,
  );
}
