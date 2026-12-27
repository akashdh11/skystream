import 'dart:io' show SocketException;

/// The connection to a name that the DNS over HTTPS service blocks: it answers
/// `0.0.0.0` for it, as a filtering service does.
///
/// dio reports it like every [SocketException], as a connection error. It is no
/// outage, though: another try gets the same answer, and the person asked for
/// the filter.
final class DohBlockedException extends SocketException {
  /// The connection to [host] at [port].
  DohBlockedException({required String host, required int port})
    : super('Blocked by the DNS over HTTPS service, host: $host, port: $port');
}
