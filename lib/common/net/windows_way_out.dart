/// Whether Windows knows a way from the device to the internet:
/// [windowsKnowsWayOut].
library;

import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Two addresses out there, as Windows' `sockaddr` has them. Nobody has them:
/// they are for books alone (RFC 5737 and 3849).
const List<List<int>> _outThere = [
  [
    ...[2, 0], ...[0, 0], // AF_INET, and no port.
    ...[192, 0, 2, 1],
    ...[0, 0, 0, 0, 0, 0, 0, 0],
  ],
  [
    ...[23, 0], ...[0, 0], ...[0, 0, 0, 0], // AF_INET6, no port and no flow.
    ...[0x20, 0x01, 0x0d, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],
    ...[0, 0, 0, 0],
  ],
];

/// Whether Windows would know where to send something for the internet, over
/// IPv4 or IPv6. It is asked at once, and nothing is sent.
///
/// An address says less: the adapters of virtual machines (WSL, Hyper-V) have
/// one all the time, which leads to those alone.
bool windowsKnowsWayOut() => using((arena) {
  final bestInterface = DynamicLibrary.open('iphlpapi.dll')
      .lookupFunction<
        Uint32 Function(Pointer<Uint8> address, Pointer<Uint32> index),
        int Function(Pointer<Uint8> address, Pointer<Uint32> index)
      >('GetBestInterfaceEx');
  final index = arena<Uint32>();
  return _outThere.any((address) {
    final at = arena<Uint8>(address.length);
    at.asTypedList(address.length).setAll(0, address);
    return bestInterface(at, index) == 0;
  });
});
