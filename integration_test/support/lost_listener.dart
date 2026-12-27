/// iOS takes a suspended app's listening sockets, which no test can bring
/// about on a simulator. This does the same to one of them (plan NP-05, Task
/// 15C).
library;

import 'dart:ffi';

/// Takes the socket that listens on [port] from whoever has it in this
/// process, and says whether there was one. In its place its owner finds a new
/// socket, on which nobody listens: its number stays its own, so nothing else
/// of the process gets hurt when the owner closes it. For iOS alone.
bool loseListener(int port) {
  final libc = DynamicLibrary.process();
  final malloc = libc
      .lookupFunction<
        Pointer<Uint8> Function(Size),
        Pointer<Uint8> Function(int)
      >('malloc');
  final free = libc
      .lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('free');
  final getsockname = libc
      .lookupFunction<
        Int Function(Int, Pointer<Uint8>, Pointer<Uint32>),
        int Function(int, Pointer<Uint8>, Pointer<Uint32>)
      >('getsockname');
  final getsockopt = libc
      .lookupFunction<
        Int Function(Int, Int, Int, Pointer<Uint8>, Pointer<Uint32>),
        int Function(int, int, int, Pointer<Uint8>, Pointer<Uint32>)
      >('getsockopt');
  final socket = libc
      .lookupFunction<Int Function(Int, Int, Int), int Function(int, int, int)>(
        'socket',
      );
  final dup2 = libc
      .lookupFunction<Int Function(Int, Int), int Function(int, int)>('dup2');
  final close = libc.lookupFunction<Int Function(Int), int Function(int)>(
    'close',
  );

  // An address or an option's value of up to 256 bytes, and its length.
  final memory = malloc(260);
  final size = (memory + 256).cast<Uint32>();
  try {
    for (var fd = 0; fd < 4096; fd++) {
      size.value = 256;
      if (getsockname(fd, memory, size) != 0) continue;
      // The port is at the same place in an IPv4 and an IPv6 address.
      if (memory[2] << 8 | memory[3] != port) continue;
      size.value = 256;
      if (getsockopt(fd, _tcp, _tcpConnectionInfo, memory, size) != 0) continue;
      // The connection's state comes first.
      if (memory[0] != _listens) continue;
      final other = socket(_afInet, _sockStream, 0);
      if (other < 0) return false;
      final taken = dup2(other, fd) == fd;
      close(other);
      return taken;
    }
    return false;
  } finally {
    free(memory);
  }
}

// Darwin's numbers. It has no SO_ACCEPTCONN to ask.
const _tcp = 6;
const _tcpConnectionInfo = 0x106;
const _listens = 1;
const _afInet = 2;
const _sockStream = 1;
