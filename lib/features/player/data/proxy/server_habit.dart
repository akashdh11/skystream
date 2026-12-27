/// What the proxy finds out about servers and the app remembers (plan NP-05).
library;

import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;

/// What a server does that counts from the first request on.
enum ServerHabit {
  /// It takes one request at a time.
  oneAtATime,

  /// It refuses a request for all from a place on (`bytes=0-`), or hangs up on
  /// it, and sends what has an end.
  wantsEnds,

  /// It refuses a request for much, and sends a part that is short enough.
  wantsParts,

  /// It refuses who calls itself a browser, and lets others in.
  refusesBrowsers,

  /// It refuses all but browsers.
  onlyBrowsers;

  /// Those about the name of who asks. A server has one of them at most.
  static const Set<ServerHabit> ofNames = {refusesBrowsers, onlyBrowsers};
}

/// What the players that are built on ffmpeg say of themselves.
const String _ffmpeg = 'Lavf/61.7.100';

bool _isBrowsers(String agent) => agent.contains('Mozilla/');

/// A name of the other kind than [agent]: one of no browser for a browser's,
/// and a browser's for any other.
String otherAgentThan(String agent) =>
    _isBrowsers(agent) ? _ffmpeg : kDefaultBrowserUserAgent;

/// What a server does that refuses [agent], and lets [otherAgentThan] in.
ServerHabit habitAgainst(String agent) =>
    _isBrowsers(agent) ? ServerHabit.refusesBrowsers : ServerHabit.onlyBrowsers;

/// The name for a server with the [habit], one of [ServerHabit.ofNames], of a
/// source that calls itself [own]. Null without one: nothing is known then.
String? agentAt(ServerHabit? habit, {required String own}) => switch (habit) {
  null => null,
  _ => habit == habitAgainst(own) ? otherAgentThan(own) : own,
};

/// Which names a server has refused a source for before the proxy asks for it.
enum NamesTried {
  /// None that the app knows of.
  none,

  /// The source's own: the engine has asked by itself. It goes under the other one.
  own,

  /// That and the other one, or one of them has let it in: a check has asked.
  both,
}

/// What the app knows by then of a source's server, one of [ServerHabit.ofNames],
/// and of the source.
typedef KnownNames = ({ServerHabit? habit, NamesTried tried});

/// Hears of a server, as host and port, that it has a habit, or that it hasn't
/// after all.
typedef HabitFound = void Function(
  String server,
  ServerHabit habit, {
  required bool isSo,
});

/// The habits of servers, by [serverKeyOf].
typedef ServerHabits = Map<String, Set<ServerHabit>>;

/// The name under which [server] is written down, a host and its port: a short
/// hash, so that nobody can read there where somebody has watched.
String serverKeyOf(String server) =>
    sha256.convert(utf8.encode(server)).toString().substring(0, 16);
