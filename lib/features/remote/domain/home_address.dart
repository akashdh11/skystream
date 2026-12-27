import 'dart:io';

/// Whether [address] is of a home network, or this device's own: the private
/// ranges and the ones a device gives itself. A mobile network and a public one
/// are none of them.
bool isAtHome(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return address.isLoopback;
  if (address.isLoopback) return true;
  return switch (address.rawAddress) {
    [10, ...] || [192, 168, ...] || [169, 254, ...] => true,
    [172, final second, ...] => second >= 16 && second < 32,
    _ => false,
  };
}

/// [address], which came in a link or was typed, as one of another device at
/// home; null for anything else: a name, or this device itself, where another
/// app might wait.
InternetAddress? homeAddressOf(String address) =>
    switch (InternetAddress.tryParse(address.trim())) {
      final parsed?
          when parsed.type == InternetAddressType.IPv4 &&
              !parsed.isLoopback &&
              isAtHome(parsed) =>
        parsed,
      _ => null,
    };

/// "192.168.1.20:40123", as a device shows it, typed on a phone; null for
/// anything else.
({String address, int port})? homePlaceOf(String text) {
  final parts = text.replaceAll(RegExp(r'\s'), '').split(':');
  if (parts.length != 2) return null;
  final address = homeAddressOf(parts.first)?.address;
  final port = int.tryParse(parts.last) ?? 0;
  return address == null || port < 1 || port > 65535
      ? null
      : (address: address, port: port);
}

/// The home addresses among those of a device's [networks], each by its name
/// and address, the likeliest first: a computer has networks of its own for its
/// virtual machines and its VPN, which no phone is in, and an address that a
/// device gave itself helps only where nothing better is there.
List<String> homeAddressesOf(
  Iterable<({String network, InternetAddress address})> networks,
) {
  int rank(({String network, InternetAddress address}) one) =>
      (_ofItsOwn.hasMatch(one.network) ? 2 : 0) +
      (one.address.isLinkLocal ? 1 : 0);
  final atHome = [
    for (final one in networks)
      if (isAtHome(one.address) && !one.address.isLoopback) one,
  ];
  return [
    for (final wanted in const [0, 1, 2, 3])
      for (final one in atHome)
        if (rank(one) == wanted) one.address.address,
  ];
}

/// The names that systems give networks which are no Wi-Fi and no cable.
final _ofItsOwn = RegExp(
  r'^(bridge|br-|virbr|vmnet|vnic|vbox|docker|podman|veth|lxc|lxd|utun|tun|tap'
  r'|ppp|wg|zt|tailscale)|virtual|vmware|hyper-v|vethernet|wsl|vpn|host-only',
  caseSensitive: false,
);
