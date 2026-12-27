import 'package:sky_net/sky_net.dart' show mirrorHostMatches;

import '../plain.dart';

/// What an extension has said of a link for all addresses that its list names
/// (plan 5D, R1). A film has one address, and needs none of it.
final class SiteRules with Plain {
  const SiteRules({
    this.mirrors = const [],
    this.cookies = const {},
    this.hasOwnReferer = false,
  });

  factory SiteRules.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return SiteRules(
      mirrors: from.names('mirrors').toList(),
      cookies: from.names('cookies'),
      hasOwnReferer: from.read('ownReferer'),
    );
  }

  /// The hosts that serve the same films: `cdn.example`, or a word like
  /// `nm-cdn` that is one whole label of a host.
  final List<String> mirrors;

  /// The names of the link's cookies that go to every host. A [mirrors] host
  /// gets all of the link's, any other one only these.
  final Set<String> cookies;

  /// Whether the link's `Referer` was made from its own address, since the
  /// extension had named none. Each address then gets the one of its own.
  final bool hasOwnReferer;

  /// Whether [host] serves the same films as the link's.
  bool isMirror(String host) =>
      mirrors.any((entry) => mirrorHostMatches(host, entry));

  @override
  Map<String, Object?> toPlain() => {
    'mirrors': mirrors,
    'cookies': cookies.toList()..sort(),
    'ownReferer': hasOwnReferer,
  };

  @override
  String toString() => 'SiteRules';
}
