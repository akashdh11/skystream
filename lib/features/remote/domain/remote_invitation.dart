import 'package:flutter/foundation.dart';
import 'package:skystream/features/remote/domain/home_address.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show nameOf;

/// What the code picture on a TV or a computer holds: where the device is, and
/// the digits that stand beside the picture. The phone's camera opens the app
/// with it.
///
/// Anybody can make such a link, a web page too. So the app only asks with it,
/// and connects once the person has said yes, and only within a home network.
@immutable
final class RemoteInvitation {
  const RemoteInvitation({
    required this.id,
    this.name,
    required this.addresses,
    required this.port,
    required this.digits,
  });

  final String id;
  final String? name;

  /// Where it is, the likeliest first.
  final List<String> addresses;
  final int port;
  final String digits;

  /// So many addresses go into a picture that a camera can still read.
  static const int _mostAddresses = 3;

  /// Where a link with an invitation leads: the remote's page in Settings.
  static const String path = '/settings/remote';

  static const String _scheme = 'skystreamapp', _host = 'open';

  /// The link, without the [name] where [fits] says that it is too long.
  String link({bool Function(String link)? fits}) {
    String of({required bool named}) => Uri(
      scheme: _scheme,
      host: _host,
      path: path,
      queryParameters: {
        'id': id,
        'at': addresses.take(_mostAddresses).join(','),
        'port': '$port',
        'code': digits,
        if (named) 'name': ?name,
      },
    ).toString();
    final whole = of(named: true);
    return fits == null || fits(whole) ? whole : of(named: false);
  }

  /// The invitation in a link's [query], or null for none that is whole.
  static RemoteInvitation? of(Map<String, String> query) {
    final id = query['id'] ?? '';
    final port = int.tryParse(query['port'] ?? '') ?? 0;
    final digits = query['code'] ?? '';
    final addresses = [
      for (final address in (query['at'] ?? '').split(',').take(_mostAddresses))
        ?homeAddressOf(address)?.address,
    ];
    if (id.isEmpty ||
        id.length > 64 ||
        port < 1 ||
        port > 65535 ||
        addresses.isEmpty ||
        !isDigits(digits)) {
      return null;
    }
    return RemoteInvitation(
      id: id,
      name: nameOf(query['name']),
      addresses: addresses,
      port: port,
      digits: digits,
    );
  }

  /// The digits in [text], the first six, as 0 to 9: a keyboard may write them
  /// in the letters of Hindi, Kannada, Arabic or Persian.
  static String digitsIn(String text) {
    final digits = StringBuffer();
    for (final rune in text.runes) {
      for (final zero in const [0x30, 0x966, 0xCE6, 0x660, 0x6F0]) {
        if (rune >= zero && rune < zero + 10 && digits.length < 6) {
          digits.write(rune - zero);
        }
      }
    }
    return '$digits';
  }

  /// Whether [text] is six digits.
  static bool isDigits(String text) => RegExp(r'^[0-9]{6}$').hasMatch(text);

  @override
  String toString() => 'RemoteInvitation';
}
