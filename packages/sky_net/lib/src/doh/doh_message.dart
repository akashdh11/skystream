import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// What an answer says: its response code, the first IPv4 address in it, if it
/// has one, and how long that may be kept.
typedef DnsReading = ({int code, String? address, Duration lifetime});

/// The type of record that holds an IPv4 address, `A`.
const int _typeA = 1;

/// The class of every record of the internet, `IN`.
const int _classIn = 1;

final RegExp _label = RegExp(r'^[A-Za-z0-9_-]{1,63}$');

/// Whether DNS can be asked for [host]: labels of 1 to 63 letters, digits,
/// hyphens and underscores, 253 characters at most. A dot may end it.
bool isDnsName(String host) {
  final name = _withoutLastDot(host);
  return name.length <= 253 && name.split('.').every(_label.hasMatch);
}

String _withoutLastDot(String host) =>
    host.endsWith('.') ? host.substring(0, host.length - 1) : host;

/// Fails if an answer about [name] came to the question for [host].
void _checkIsAbout(String name, String host) {
  if (_withoutLastDot(name).toLowerCase() !=
      _withoutLastDot(host).toLowerCase()) {
    throw const FormatException('A DNS answer about another name');
  }
}

/// The DNS message (RFC 1035) that asks for the IPv4 address of [host], which
/// must be a name in the sense of [isDnsName].
///
/// Its id is 0, so that the question for a name is the same each time and a
/// cache on the way can know it (RFC 8484, section 4.1), and it wants the
/// service to ask on ("recursion desired").
Uint8List dnsQuestion(String host) {
  final message = BytesBuilder()
    ..add(const [0, 0, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0]);
  for (final label in _withoutLastDot(host).split('.')) {
    message
      ..addByte(label.length)
      ..add(ascii.encode(label));
  }
  message.add(const [0, 0, _typeA, 0, _classIn]);
  return message.takeBytes();
}

/// Reads the answer about [host] in the standard form, a DNS message (RFC 1035).
///
/// It reads from front to back and never past the end, or past the end of a
/// record. The question that an answer repeats must be the one for [host]; one
/// that repeats none is taken at its word. Every other name is stepped over, a
/// pointer to another place included, so no pointer can lead it round in
/// circles.
///
/// Throws a [FormatException] if [message] is no answer that can be read.
DnsReading readDnsMessage(Uint8List message, String host) {
  final reader = _Reader(message)..skip(2);
  final flags = reader.uint16();
  if (flags & 0x8000 == 0) {
    throw const FormatException('A DNS question instead of an answer');
  }
  final questions = reader.uint16();
  final answers = reader.uint16();
  // How many records come after the answers.
  reader.skip(4);
  final code = flags & 0xf;
  if (code != 0) return _noAddress(code);

  for (var i = 0; i < questions; i++) {
    if (i == 0) {
      _checkIsAbout(reader.name(), host);
    } else {
      reader.skipName();
    }
    reader.skip(4);
  }
  for (var i = 0; i < answers; i++) {
    reader.skipName();
    final type = reader.uint16();
    final recordClass = reader.uint16();
    final seconds = reader.int32();
    final data = reader.bytes(reader.uint16());
    if (type != _typeA || recordClass != _classIn) continue;
    if (data.length != 4) {
      throw const FormatException('An IPv4 address of another length');
    }
    return (code: 0, address: data.join('.'), lifetime: _lifetime(seconds));
  }
  return _noAddress(0);
}

/// Reads the answer about [host] in JSON: `Status` is the response code, and
/// `Answer`, which may be missing, holds the records. `Question`, where there is
/// one, must be the one for [host].
///
/// Throws a [FormatException] if [body] is no answer that can be read.
DnsReading readDnsJson(Uint8List body, String host) {
  const unreadable = FormatException('No DNS answer in JSON');
  final json = jsonDecode(utf8.decode(body));
  if (json is! Map<String, Object?>) throw unreadable;
  final code = json['Status'];
  final answers = json['Answer'] ?? const <Object?>[];
  if (code is! int || answers is! List<Object?>) throw unreadable;
  if (code != 0) return _noAddress(code);
  // A name in another spelling than DNS's, with a letter outside ASCII say,
  // can't be compared.
  if (json['Question'] case [{'name': final String name}, ...]
      when isDnsName(name)) {
    _checkIsAbout(name, host);
  }

  for (final answer in answers) {
    if (answer is! Map<String, Object?>) throw unreadable;
    if (answer['type'] != _typeA) continue;
    final address = answer['data'];
    final seconds = answer['TTL'] ?? 300;
    if (address is! String || seconds is! int) throw unreadable;
    if (InternetAddress.tryParse(address)?.type != InternetAddressType.IPv4) {
      throw unreadable;
    }
    return (code: 0, address: address, lifetime: _lifetime(seconds));
  }
  return _noAddress(0);
}

DnsReading _noAddress(int code) =>
    (code: code, address: null, lifetime: Duration.zero);

/// A lifetime in seconds as an answer gives it, held between nothing and a day.
/// One below nothing is one with its top bit set, which means none at all (RFC
/// 2181, section 8).
Duration _lifetime(int seconds) =>
    Duration(seconds: seconds.clamp(0, Duration.secondsPerDay));

/// Reads a DNS message from front to back. What would go past its end is a
/// [FormatException].
final class _Reader {
  _Reader(this._message) : _view = ByteData.sublistView(_message);

  final Uint8List _message;
  final ByteData _view;
  int _next = 0;

  /// Moves on by [length] bytes and returns where they begin.
  int _take(int length) {
    final start = _next;
    if (length > _message.length - start) {
      throw const FormatException('A DNS message that is cut off');
    }
    _next = start + length;
    return start;
  }

  void skip(int length) => _take(length);

  int uint8() => _message[_take(1)];

  int uint16() => _view.getUint16(_take(2));

  int int32() => _view.getInt32(_take(4));

  Uint8List bytes(int length) {
    final start = _take(length);
    return Uint8List.sublistView(_message, start, start + length);
  }

  /// Reads a name that is written out, its labels with dots between them, as the
  /// question's is: nothing comes before it that a pointer could lead to.
  /// It takes 255 bytes at the most (RFC 1035, section 2.3.4).
  String name() {
    final start = _next;
    final labels = <String>[];
    while (true) {
      final length = uint8();
      if (length == 0) return labels.join('.');
      // The label and the end of the name have to fit too.
      if (length > 63 || _next + length + 1 - start > 255) {
        throw const FormatException('A DNS name that can not be read');
      }
      labels.add(String.fromCharCodes(bytes(length)));
    }
  }

  /// Steps over a name: labels, up to the empty one, or up to a pointer to the
  /// rest of the name, which ends it.
  void skipName() {
    while (true) {
      final length = uint8();
      if (length == 0) return;
      switch (length >> 6) {
        case 0:
          skip(length);
        case 3:
          return skip(1);
        default:
          throw const FormatException('A DNS name that can not be read');
      }
    }
  }
}
