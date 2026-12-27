import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_data/seal.dart' show kPartyCodeLetters, readCode;
import 'package:sky_net/sky_net.dart' show ServerAddress;

/// What lets somebody into a party that isn't on SkyStream's server: its code, and
/// the address of the server that it is on, as one link.
///
/// The link goes round as text, in a picture and as something to open, and anybody
/// can make one, a web page too. So the app only fills in its form with it, and
/// names the server and asks before it goes there.
///
/// The code is the party's key as well: the link goes into no log.
@immutable
final class PartyInvitation {
  const PartyInvitation(this.code, this.server);

  /// As `readCode` gives it.
  final String code;
  final ServerAddress server;

  /// Where the link leads: the page in Settings with "Join with a code".
  static const String path = '/settings/general';

  static const String _code = 'party', _server = 'server';

  /// The code comes last: a full stop that a sentence puts behind the link is no
  /// part of it, and none of an address.
  String get link => Uri(
    scheme: 'skystreamapp',
    host: 'open',
    path: path,
    queryParameters: {_server: server.text, _code: code},
  ).toString();

  static final RegExp _link = RegExp(
    r'skystreamapp://open/settings/general\?[\w%.:/&=+-]+',
    caseSensitive: false,
  );

  /// The invitation in [text], which may be the whole message that it came in; or
  /// null for none.
  static PartyInvitation? find(String text) {
    final link = _link.firstMatch(text)?[0];
    if (link == null) return null;
    try {
      return inQuery(Uri.parse(link).queryParameters);
    } on FormatException {
      return null;
    }
  }

  /// The invitation in a link's [query], or null where it isn't whole.
  static PartyInvitation? inQuery(Map<String, String> query) {
    final code = readCode(query[_code] ?? '', kPartyCodeLetters);
    final server = ServerAddress.of(query[_server] ?? '');
    return code == null || server == null
        ? null
        : PartyInvitation(code, server);
  }

  /// Neither its code nor its server.
  @override
  String toString() => 'PartyInvitation';
}
