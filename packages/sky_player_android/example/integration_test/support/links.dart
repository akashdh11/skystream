import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'origin.dart';

// `tool/qoe/links.py`, a channel at links that aren't `http`. `tool/accept.sh`
// starts it beside the origin, and tells the device its port.
final _server = '10.0.2.2:${deviceProperty('debug.sky.links')}';

/// Its channel over RTSP. The head of `links.py` lists the paths.
Uri rtspUri(String path) => Uri.parse('rtsp://$_server/$path');

/// The same as a transport stream, which is sent to this device.
final udpUri = Uri.parse('udp://@:5004');

/// Why nothing that is sent over UDP can arrive here, if that is so. The way into
/// an emulator ends at the address 10.0.2.15. The one with Android 9 has given it to
/// a router of its own, and its apps live behind that, at 192.168.232.2.
Future<String?> noWayOverUdp() async {
  final own = [
    for (final it in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    ))
      for (final address in it.addresses) address.address,
  ];
  return own.any((it) => it.startsWith('10.0.2.'))
      ? null
      : 'Nothing over UDP reaches an app at $own';
}

/// The same for a group of devices, as an IPTV provider sends it. Nobody sends
/// one to an emulator, so the test itself hands on what comes, until it ends.
Future<Uri> udpGroupUri() async {
  final group = InternetAddress('239.255.71.20');
  final from = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 5004);
  final to = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  addTearDown(from.close);
  addTearDown(to.close);
  from.listen((_) {
    if (from.receive() case final it?) to.send(it.data, group, 5005);
  });
  return Uri.parse('udp://@${group.address}:5005');
}

/// Has the server do [order], and answers who is there after it.
Future<Map<String, Object?>> tellLinks(
  String order, [
  Map<String, String> query = const {},
]) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(Uri.http(_server, '/$order', query));
    final response = await request.close();
    final said = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      throw StateError("The server of the links didn't do $order: $said");
    }
    return jsonDecode(said) as Map<String, Object?>;
  } finally {
    client.close(force: true);
  }
}
