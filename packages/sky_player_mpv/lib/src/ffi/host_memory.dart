import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../engine/memory_share.dart';

/// The memory of this computer, or null where nobody tells.
HostMemory? hostMemory() {
  if (Platform.isWindows) return _ofWindows();
  if (!Platform.isLinux) return null;
  try {
    return memoryIn(File('/proc/meminfo').readAsStringSync());
  } on FileSystemException {
    return null;
  }
}

/// What Linux says of it in the file `/proc/meminfo`.
HostMemory? memoryIn(String meminfo) {
  int? bytes(String name) {
    final line = RegExp('^$name: +([0-9]+) kB', multiLine: true);
    final number = int.tryParse(line.firstMatch(meminfo)?[1] ?? '');
    return number == null ? null : number * 1024;
  }

  final total = bytes('MemTotal'), free = bytes('MemAvailable');
  return total == null || free == null ? null : (total: total, free: free);
}

HostMemory? _ofWindows() => using((arena) {
  final status = arena<_MemoryStatus>();
  status.ref.length = sizeOf<_MemoryStatus>();
  if (_globalMemoryStatusEx(status) == 0) return null;
  return (total: status.ref.totalPhys, free: status.ref.availPhys);
});

/// `MEMORYSTATUSEX`.
final class _MemoryStatus extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int load;
  @Uint64()
  external int totalPhys;
  @Uint64()
  external int availPhys;
  @Array(5)
  external Array<Uint64> others;
}

final _globalMemoryStatusEx = DynamicLibrary.open('kernel32.dll')
    .lookupFunction<
      Int32 Function(Pointer<_MemoryStatus>),
      int Function(Pointer<_MemoryStatus>)
    >('GlobalMemoryStatusEx', isLeaf: true);
