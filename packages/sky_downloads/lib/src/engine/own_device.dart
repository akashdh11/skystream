import 'dart:io';
import 'dart:typed_data';

/// Whether a link to the host [from] may lead to the host [to]: by what its
/// lists and their keys name, or by a redirect.
///
/// A stranger's link leads neither to this device nor to the home network, where
/// a router or a printer would be asked in the person's name. People also watch
/// from a server at home: such a link may lead to others there, but still not to
/// this device, and only a link to this device itself may lead anywhere.
///
/// Only names and numbers are looked at. A site can still have a name of the web
/// lead here, and gets nothing by it. A server at home that has such a name can
/// only be followed to others by their names.
bool mayLeadTo(String to, {required String from}) =>
    isOwnDevice(from) || !isOwnDevice(to) && (isAtHome(from) || !isAtHome(to));

/// Whether [host], that of an address, names this device itself.
///
/// What a stranger's list or a site's redirect names must not make the app ask
/// its own proxy, or another program here. A number that nobody can read counts
/// as this device: somebody else might read it so.
bool isOwnDevice(String host) {
  final name = _nameOf(host);
  if (_ownNames.contains(name) || name.endsWith('.localhost')) return true;
  if (_numberOf(name) case final number?) return _isOwn(number);
  return _isNumber.hasMatch(name);
}

/// Whether [host] is in the network at home: by its number, which is private,
/// link-local or unique-local, or by a name that nobody has on the web.
bool isAtHome(String host) {
  final name = _nameOf(host);
  return switch (_numberOf(name)) {
    null => name.isNotEmpty && _homeName.hasMatch(name),
    [10, _, _, _] || [192, 168, _, _] || [169, 254, _, _] => true,
    [172, final next, _, _] => next >> 4 == 1,
    // Between a provider and its customers, and what such as Tailscale use.
    [100, final next, _, _] => next >> 6 == 1,
    [final first, final next, ...] && Uint8List(length: 16) =>
      // fc00::/7 and fe80::/10.
      first >> 1 == 0x7E || first == 0xFE && next >> 6 == 2,
    _ => false,
  };
}

/// One word, or an ending that is kept for networks at home.
final RegExp _homeName = RegExp(
  r'^[^.]+$|\.(?:local|lan|home|internal|home\.arpa)$',
);

/// What systems call this device in their list of hosts.
const Set<String> _ownNames = {
  ...{'localhost', 'localhost.localdomain', 'localhost4', 'localhost6'},
  ...{'localhost4.localdomain4', 'localhost6.localdomain6'},
  ...{'ip6-localhost', 'ip6-loopback'},
};

/// [host] in small letters, without the dot of a full name and without the line
/// that a number of the new kind can name: `fe80::1%eth0`.
String _nameOf(String host) {
  final name = host.toLowerCase().replaceFirst(_line, '');
  return name.endsWith('.') ? name.substring(0, name.length - 1) : name;
}

final RegExp _line = RegExp('(?<=:[^%]*)%.*');

/// The bytes of the number that [name] is, four for one of the old kind, however
/// it is written. Null when it is a name, or no number that anybody can read.
Uint8List? _numberOf(String name) {
  if (InternetAddress.tryParse(name)?.rawAddress case final bytes?) {
    return _oldIn(bytes) ?? bytes;
  }
  // The system reads 127.1, 0x7f000001 and 2130706433 as numbers too.
  final whole = _isNumber.hasMatch(name) ? _wholeOf(name) : null;
  return whole == null
      ? null
      : (Uint8List(4)..buffer.asByteData().setUint32(0, whole));
}

/// No name ends so: the last part of one has a letter.
final RegExp _isNumber = RegExp(r'(?:^|\.)(?:\d+|0x[0-9a-f]*)$');

bool _isOwn(Uint8List number) =>
    number.length == 4 && (number[0] == 127 || number[0] == 0);

/// The address of the old kind inside [bytes], one of the new kind: `::ffff:`
/// stands before it, or nothing. `::` and `::1` are such ones too.
Uint8List? _oldIn(Uint8List bytes) {
  if (bytes.length != 16 || bytes.take(10).any((byte) => byte != 0)) {
    return null;
  }
  final isMapped =
      bytes[10] == 0xff && bytes[11] == 0xff ||
      bytes[10] == 0 && bytes[11] == 0;
  return isMapped ? Uint8List.sublistView(bytes, 12) : null;
}

/// The number that [name] stands for, in any of the ways of `inet_aton`: one to
/// four parts, each of them decimal, octal or hexadecimal. The last one fills
/// what is left.
int? _wholeOf(String name) {
  final parts = name.split('.');
  if (parts.length > 4) return null;
  var whole = 0;
  for (final (k, part) in parts.indexed) {
    final value = _partOf(part);
    if (value == null) return null;
    final isLast = k == parts.length - 1;
    final bits = isLast ? 32 - 8 * k : 8;
    if (value >> bits != 0) return null;
    whole = whole << bits | value;
  }
  return whole;
}

int? _partOf(String part) {
  final (digits, radix) = part.startsWith('0x')
      ? (part.substring(2), 16)
      : part.startsWith('0')
      ? (part, 8)
      : (part, 10);
  final short = digits.replaceFirst(RegExp('^0+'), '');
  if (digits.isEmpty || short.length > 11) return null;
  final value = short.isEmpty ? 0 : int.tryParse(short, radix: radix);
  return value == null || value < 0 ? null : value;
}
