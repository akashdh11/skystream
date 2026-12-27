import 'package:sky_data/seal.dart' show kDeviceCodeLetters, readCode;
import 'package:sky_net/sky_net.dart' show ServerAddress;

/// The link in the code picture of "Add a device".
///
/// It holds the code that stands beside the picture, and the address of the server
/// where that isn't SkyStream's: no name, and never the key that the devices share.
/// The code works once and runs out within minutes.
///
/// Anybody can make such a link, a web page too. So the app only asks with it.
abstract final class SyncLink {
  /// Where it leads: Backup & sync in Settings.
  static const String path = '/settings/backup';

  static const String _code = 'code', _server = 'server';

  /// The link with [code], for a sync over [server], or over SkyStream's for null.
  static String of(String code, {ServerAddress? server}) => Uri(
    scheme: 'skystreamapp',
    host: 'open',
    path: path,
    queryParameters: {_code: code, _server: ?server?.text},
  ).toString();

  /// The code in a link's [query] and the server that it names, null for
  /// SkyStream's; or null for no code that can be one, and where the server is
  /// none: the code would be asked for in the wrong place.
  static ({String code, ServerAddress? server})? read(
    Map<String, String> query,
  ) {
    final code = readCode(query[_code] ?? '', kDeviceCodeLetters);
    if (code == null) return null;
    final named = query[_server];
    if (named == null) return (code: code, server: null);
    final server = ServerAddress.of(named);
    return server == null ? null : (code: code, server: server);
  }
}
