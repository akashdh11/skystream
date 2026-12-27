import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../../../common/net/local_proxy_provider.dart' show localProxyProvider;
import '../data/known_servers.dart';
import '../data/proxy/server_habit.dart';
import 'delivery_plan.dart' show mayHaveOtherForm, mayHaveOtherName;

/// How long a server counts as one that says nothing over IPv6. That is for the
/// network one is in: the next one may have an IPv6 that works
/// ([ProxiedServers.changesNetwork]).
const Duration _kSilentFor = Duration(hours: 1);

/// The servers that the engine can't play from by itself, and why the app's
/// proxy can ([ProxyReason]). One comes in once a picture was seen that way.
///
/// Known for as long as the app runs, so that the next episode and the next film
/// from there take that way at once, and for a week where the reason is one that
/// [KnownServers] keeps. So is one that is known there to look at the name of who
/// asks, or how, for as long as it is: the proxy has the name that it lets in, and
/// the form.
final proxiedServersProvider = Provider<ProxiedServers>(
  (ref) => ProxiedServers(
    ref.watch(knownServersProvider),
    () => ref.read(localProxyProvider).changesNetwork(),
  ),
);

final class ProxiedServers {
  /// [_tellsProxy] hears of another network, too.
  ProxiedServers([this._known, this._tellsProxy]);

  final KnownServers? _known;
  final void Function()? _tellsProxy;
  final Map<String, ProxyReason> _reasons = <String, ProxyReason>{};

  /// Those that are one for [ProxyReason.silence], and until when.
  final Map<String, DateTime> _silent = <String, DateTime>{};

  /// Why the server of [source] is one of them, or null when it isn't.
  ProxyReason? reasonFor(RemoteSource source) {
    final server = _serverOf(source.uri);
    return _reasons[server] ??
        _known?.proxiedFor(server) ??
        (_silent[server]?.isAfter(clock.now()) ?? false
            ? ProxyReason.silence
            : null) ??
        (_known?.habitOfNames(server) != null && mayHaveOtherName(source)
            ? ProxyReason.agent
            : null) ??
        (_wantsForm(server) && mayHaveOtherForm(source)
            ? ProxyReason.parts
            : null);
  }

  bool _wantsForm(String server) => const [
    ServerHabit.wantsEnds,
    ServerHabit.wantsParts,
  ].any((habit) => _known?.has(server, habit) ?? false);

  /// The server of [address] is one from now on. Not for [ProxyReason.agent] and
  /// [ProxyReason.parts]: the proxy says by itself what it has found out of names
  /// and forms, and takes that back.
  void add(Uri address, ProxyReason reason) {
    if (reason == ProxyReason.agent || reason == ProxyReason.parts) return;
    final server = _serverOf(address);
    if (reason == ProxyReason.silence) {
      _silent[server] = clock.now().add(_kSilentFor);
      return;
    }
    _reasons[server] = reason;
    _known?.keepProxied(server, reason);
  }

  /// The device is in another network. Who was silent in the one before may speak
  /// in this.
  void changesNetwork() {
    _silent.clear();
    _tellsProxy?.call();
  }

  static String _serverOf(Uri address) => '${address.host}:${address.port}';
}
