/// Why a request got no answer, as far as a person can do something about it
/// (plan 6C-R3 and 6C-R5).
enum ExtensionHttpReason {
  /// No server goes by that name: the lookup failed, or the person's DNS
  /// service blocks it.
  noHost,

  /// No connection came about, or it broke: refused, reset, closed before the
  /// answer was whole, or no way to the network.
  refused,

  /// No answer came in time.
  timeout,

  /// There was a connection, and no safe one could be made of it: a
  /// certificate refused, or a server that speaks no TLS.
  insecure,

  /// Anything else, a cancel and a body over its cap among them.
  other,
}
