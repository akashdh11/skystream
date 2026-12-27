import 'dart:io' show InternetAddress, InternetAddressType;

import 'package:meta/meta.dart';

/// Where our own server for sync and watch parties is (`server/README.md`), as
/// the build says it: `--dart-define=SKYSTREAM_SERVER=https://…`. Empty in a
/// build without one, which offers neither until somebody enters their own.
const String kSyncServer = String.fromEnvironment('SKYSTREAM_SERVER');

/// The address of a server for sync and watch parties: SkyStream's, or one that
/// somebody runs themselves (`docs/own-server.md`).
///
/// It is a scheme, a host and a port and nothing else, so what the app shows of
/// it ([name]) is where it goes. It says who somebody's friends are or what their
/// own network is called, so it stands in no log and no report: [toString] tells
/// nothing of it.
@immutable
final class ServerAddress {
  const ServerAddress._(this._base);

  final Uri _base;

  /// The address in [text], or null for none: see [read].
  static ServerAddress? of(String text) => read(text).address;

  /// The address that somebody has typed, pasted or scanned.
  ///
  /// It has to be `https`. Only in the home network plain `http` will do, where a
  /// small computer has no certificate: for a name without a dot, one that ends in
  /// `.local`, and the addresses that no router lets out. [wantsHttps] says that it
  /// would be one but for that. The name is taken as it is typed and never looked
  /// up for it.
  ///
  /// Left out, the scheme is `https`, and `http` in the home network. A path, a
  /// question or a name before the host make it none, and so does a letter that is
  /// no plain one: two different names could look the same.
  static ({ServerAddress? address, bool wantsHttps}) read(String text) {
    const none = (address: null, wantsHttps: false);
    final typed = text.trim();
    final hasScheme = typed.contains('://');
    final uri = Uri.tryParse(hasScheme ? typed : 'https://$typed');
    // An escaped letter would be another name than the one that was typed.
    if (uri == null ||
        typed.contains('%') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !const {'', '/'}.contains(uri.path)) {
      return none;
    }
    final isAtHome = _isAtHome(uri.host);
    if (isAtHome == null) return none;
    final scheme = hasScheme
        ? uri.scheme
        : isAtHome
        ? 'http'
        : 'https';
    if (scheme != 'https' && scheme != 'http') return none;
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return none;
    if (scheme == 'http' && !isAtHome) return (address: null, wantsHttps: true);
    return (
      address: ServerAddress._(
        Uri(
          scheme: scheme,
          host: uri.host,
          port: uri.hasPort ? uri.port : null,
        ),
      ),
      wantsHttps: false,
    );
  }

  static final RegExp _label = RegExp(
    r'^[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9_])?$',
  );
  static final RegExp _number = RegExp(r'^([0-9]+|0x[0-9a-f]*)$');
  static final RegExp _four = RegExp(
    r'^(0|[1-9][0-9]{0,2})(\.(0|[1-9][0-9]{0,2})){3}$',
  );

  /// Whether [host] is in the home network, or null when it is no host that the
  /// app takes.
  static bool? _isAtHome(String host) {
    if (host.contains(':')) {
      if (host.contains('%')) return null;
      final address = InternetAddress.tryParse(host);
      if (address == null || address.type != InternetAddressType.IPv6) {
        return null;
      }
      final [first, second, ...] = address.rawAddress;
      return address.isLoopback ||
          first & 0xfe == 0xfc ||
          first == 0xfe && second & 0xc0 == 0x80;
    }
    final labels = host.split('.');
    if (host.length > 253 || !labels.every(_label.hasMatch)) return null;
    // The system reads a number as an address, "134744072" too, and a zero before
    // one as another way to count.
    if (_number.hasMatch(labels.last)) {
      if (!_four.hasMatch(host)) return null;
      final [a, b, c, d] = [for (final label in labels) int.parse(label)];
      if ([a, b, c, d].any((part) => part > 255)) return null;
      return switch ((a, b)) {
        (10, _) || (127, _) || (192, 168) || (169, 254) => true,
        (172, >= 16 && <= 31) => true,
        _ => false,
      };
    }
    return labels.length == 1 || labels.last == 'local';
  }

  /// The address of [path] on the server, as a socket's when [isSocket].
  Uri at(String path, {bool isSocket = false}) => _base.replace(
    scheme: isSocket
        ? _base.isScheme('https')
              ? 'wss'
              : 'ws'
        : null,
    path: path,
  );

  /// What a person knows it by: its host, with the port where it names one.
  String get name => _base.authority;

  /// All of it, as it is kept, and as a link carries it.
  String get text => '$_base';

  @override
  bool operator ==(Object other) =>
      other is ServerAddress && other._base == _base;

  @override
  int get hashCode => _base.hashCode;

  @override
  String toString() => 'ServerAddress';
}
