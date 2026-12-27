import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../../../core/services/local_proxy_service.dart';
import '../data/known_servers.dart';
import '../data/proxy/proxy_gateway.dart' show LocalProxyGateway;
import '../data/proxy/proxy_providers.dart';
import '../data/proxy/server_habit.dart' show ServerHabit;
import '../data/proxy/several_reads.dart' show SlowWay;
import '../data/proxy/speed_trial.dart' show TrialResult;

/// What new connections to a film's server bring, measured at the place [at] in
/// it, from 0 to 1. [lasts] is how long the film is played. Null when nobody can
/// tell, or not [within] that time. It never throws.
typedef SlowHostTrial = Future<TrialResult?> Function(
  RemoteSource source, {
  required double at,
  required Duration lasts,
  required Duration? within,
});

/// Ends the trial that runs at the server of [source], if one does.
typedef SlowHostTrialEnd = void Function(RemoteSource source);

/// Has the app's proxy read the server of [source] as [way] says.
typedef SlowHostReader = void Function(RemoteSource source, SlowWay way);

/// Whether the app's proxy still reads the server of [source] that way. It ends
/// that where it hasn't helped. [lasts] is how long that film is played.
typedef SlowHostCheck = Future<bool> Function(
  RemoteSource source, {
  required Duration lasts,
});

/// The servers that slow each connection.
///
/// Known for as long as the app runs, and for a week by [KnownServers], so that
/// the next film from there is read the better way from its start.
final slowHostsProvider = Provider<SlowHosts>((ref) {
  LocalProxyGateway? proxy() => switch (ref.read(proxyGatewayProvider)) {
    final LocalProxyGateway gateway => gateway,
    _ => null,
  };
  return SlowHosts(
    (source, {required at, required lasts, required within}) async =>
        proxy()?.measure(source, at: at, lasts: lasts, within: within),
    ends: (source) => proxy()?.endTrial(source),
    reads: (source, way) => proxy()?.readSlow(source, way),
    still: (source, {required lasts}) async =>
        await proxy()?.stillSlow(source, lasts: lasts) ?? true,
    known: ref.watch(knownServersProvider),
  );
});

/// Servers whose connection gives less than a film needs, while others would
/// give more. The app's proxy reads a film from there.
///
/// What was measured is a finding at first. Only who [takes] it, for a film that
/// doesn't get enough by then either, makes the server a slow one: a film that
/// has recovered meanwhile is best left alone.
final class SlowHosts {
  SlowHosts(
    this._measure, {
    required this._reads,
    this._ends = _nothing,
    this._still = _always,
    this._known,
  });

  static void _nothing(RemoteSource source) {}

  static Future<bool> _always(
    RemoteSource source, {
    required Duration lasts,
  }) async => true;

  /// For how long a server isn't measured again: that takes some of the line,
  /// while a film waits for it.
  static const Duration _rest = Duration(minutes: 5);

  /// How long the connections of a line that stood still take at the most to make
  /// up for it. What they bring by then says nothing.
  static const Duration _makesUp = Duration(seconds: 5);

  /// For how long a finding holds. What a server gives changes.
  static const Duration _holds = Duration(minutes: 1);

  final SlowHostTrial _measure;
  final SlowHostTrialEnd _ends;
  final SlowHostReader _reads;
  final SlowHostCheck _still;
  final KnownServers? _known;
  final Set<String> _slow = <String>{};

  /// Those that the proxy is asked about right now.
  final Set<String> _checked = <String>{};
  final Map<String, ({SlowWay way, DateTime at})> _found = {};
  final Map<String, DateTime> _asked = <String, DateTime>{};
  final Set<String> _asking = <String>{};

  /// Those that had too little time to be measured, and whether that was while a
  /// film opened. They get another as soon as there is no such limit, or once the
  /// film has shown its picture: before that it is another limit.
  final Map<String, bool> _cut = {};

  /// Those whose line stood still while they were measured, and when that was over.
  /// A no is wrong there now and then, so they are asked once more, by a film that
  /// stands.
  final Map<String, DateTime> _stoodStill = {};

  /// Those that have refused the last trial beside nothing but the film.
  final Set<String> _refused = <String>{};

  /// Whether [source] can be read over several connections: a film in one file
  /// on the web. An interceptor sees each request, and is made for one at a
  /// time.
  bool canHelp(RemoteSource source) => _serverOf(source) != null;

  /// Whether [source] is such a film, on a server that is known to be slow.
  bool knows(RemoteSource source) {
    final server = _serverOf(source);
    if (server == null) return false;
    if (_slow.contains(server)) return true;
    final way = _known?.wayOf(server);
    if (way == null) return false;
    _slow.add(server);
    _reads(source, way);
    return true;
  }

  /// Whether that is being found out just now ([ask]), or a better way was found
  /// that still holds and that nobody has taken yet ([takes]).
  bool isAsked(RemoteSource source) {
    final server = _serverOf(source);
    return _asking.contains(server) ||
        switch (_found[server]) {
          final found? => clock.now().difference(found.at) < _holds,
          null => false,
        };
  }

  /// Finds out whether the server of [source] would give more, with the film at
  /// the place [at], from 0 to 1, which is as long as it [lasts]. Nothing
  /// happens when that was asked not long ago, nor on a server that takes one
  /// request at a time: a trial would cost the film its own. Nor on one that
  /// sends short parts only, which are read one after the other. For what it
  /// finds see [takes].
  ///
  /// It is over [within] that time, before the film could come to stand by it.
  /// Null for a film that stands. One that [opens] has shown nothing yet.
  ///
  /// [comesWith] tells how many bytes a second the film comes with. It is asked
  /// as the trial begins, and may not know.
  ///
  /// [downloadRests] says whether a download rests for the film. Where one
  /// begins to on the way, the line gets faster by that alone: what was found
  /// counts for nothing then, and may be asked again at once.
  Future<void> ask(
    RemoteSource source, {
    required double at,
    required Duration lasts,
    required ValueListenable<bool> downloadRests,
    Duration? within,
    bool opens = false,
    Future<int?> Function()? comesWith,
  }) async {
    final server = _serverOf(source);
    if (server == null ||
        _known != null &&
            (_known.has(server, ServerHabit.oneAtATime) ||
                _known.has(server, ServerHabit.wantsParts))) {
      return;
    }
    final now = clock.now();
    final again = switch (_cut[server]) {
      null => false,
      final hasOpened => within == null || hasOpened && !opens,
    };
    final last = _asked[server];
    final hasRested = last == null || now.difference(last) >= _rest;
    if (!again && !hasRested) return;
    if (_stoodStill[server] case final then?
        when now.difference(then) < _makesUp) {
      return;
    }
    if (hasRested) _stoodStill.remove(server);
    _asked[server] = now;
    _cut.remove(server);
    final rested = downloadRests.value;
    _asking.add(server);
    int? had;
    final TrialResult? result;
    try {
      unawaited(comesWith?.call().then((bytes) => had = bytes));
      result = await _measure(source, at: at, lasts: lasts, within: within);
    } finally {
      _asking.remove(server);
    }
    final way = result?.wayFor(lasts, had: had);
    final isUnsure = way == null && (result?.isUnsure ?? false);
    final hadTooLittleTime =
        within != null && (result == null || isUnsure && result.length == 0);
    if (hadTooLittleTime || isUnsure && !_stoodStill.containsKey(server)) {
      _cut[server] = opens;
    }
    if (isUnsure) _stoodStill[server] = clock.now();
    if (result != null) _takesOne(server, isSo: result.isFirst);
    if (result?.wasRefused ?? false) return;
    if (downloadRests.value != rested) {
      _asked.remove(server);
    } else if (way != null) {
      _found[server] = (way: way, at: clock.now());
    }
  }

  /// Notes whether a trial on [server] was refused with nothing but the film
  /// beside it. Where that was so twice in a row, it takes one request at a time:
  /// the proxy doesn't see that of a film that plays without it.
  void _takesOne(String server, {required bool isSo}) {
    if (!isSo) {
      _refused.remove(server);
    } else if (!_refused.add(server)) {
      _known?.keepHabit(server, ServerHabit.oneAtATime, isSo: true);
    }
  }

  /// The film of [source] is no longer what plays: what [ask] measures there is
  /// of no use, and may be one request too many for what comes next.
  void leave(RemoteSource source) {
    if (_asking.contains(_serverOf(source))) _ends(source);
  }

  /// Whether [ask] has found a better way for the server of [source]. That is
  /// taken then: the server is a slow one from now on, and read that way.
  bool takes(RemoteSource source) {
    final server = _serverOf(source);
    final found = _found.remove(server);
    if (server == null || found == null) return false;
    if (clock.now().difference(found.at) >= _holds) {
      // Nobody has needed it. It may be asked again.
      _asked.remove(server);
      return false;
    }
    _slow.add(server);
    _known?.keepWay(server, found.way);
    _reads(source, found.way);
    return true;
  }

  /// Hears from the proxy whether its way has helped, of a film that runs dry
  /// although it is read that way. A server where it hasn't is no slow one any
  /// more, and rests like after a no. [lasts] is how long the film is played,
  /// by which the proxy knows what this one needs.
  Future<void> check(RemoteSource source, {required Duration lasts}) async {
    final server = _serverOf(source);
    if (server == null || !_slow.contains(server) || !_checked.add(server)) {
      return;
    }
    final still = await _still(source, lasts: lasts);
    _checked.remove(server);
    if (still) return;
    _slow.remove(server);
    _known?.keepWay(server, null);
    _asked[server] = clock.now();
  }

  /// The server that [source] is read from, null where several connections are
  /// of no use. What a plugin has put behind the app's proxy counts as the
  /// server behind it.
  static String? _serverOf(RemoteSource source) {
    if (source.mediaType != MediaType.progressive ||
        source.interceptorHandle != null) {
      return null;
    }
    var address = source.uri;
    if (isLoopback(address)) {
      final given = LocalProxyService.unwrap(address);
      if (given == null || given.inline) return null;
      address = given.url;
    }
    return '${address.host}:${address.port}';
  }

  /// The server that [address] is read from. Links that a plugin has put behind
  /// the app's proxy count as the servers behind it here too.
  static String serverBehind(Uri address) {
    final real = LocalProxyService.unwrap(address)?.url ?? address;
    return '${real.host}:${real.port}';
  }
}
