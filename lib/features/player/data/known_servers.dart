import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show ProxyReason;

import '../../../common/data/data_providers.dart' show preferencesProvider;
import 'proxy/server_habit.dart';
import 'proxy/several_reads.dart' show SlowWay;

/// How servers behave, as films have shown it, for [KnownServers.holds].
final knownServersProvider = Provider<KnownServers>(
  (ref) => KnownServers(ref.watch(preferencesProvider)),
);

/// What a server did the last time, so that the next film from there starts the
/// right way at once, also after the app was closed: that it gives each
/// connection little, its habits, or that an engine can't play from there by
/// itself.
///
/// A server is forgotten a week after something new was seen of it, and that is
/// found out again then: servers change. Each one is kept under its [serverKeyOf].
///
/// A server is its host and port, `films.example:443`.
final class KnownServers {
  KnownServers(this._preferences);

  static const Duration holds = Duration(days: 7);

  /// How many are kept. The one that was seen longest ago goes first.
  static const int most = 200;

  final Preferences _preferences;

  /// By the hash, the one that was seen last at the end.
  late final Map<String, _Known> _kept = _read();

  /// How the proxy reads [server], which gives each connection too little.
  SlowWay? wayOf(String server) => _of(server)?.way;

  /// Null when it is no slow one any more.
  void keepWay(String server, SlowWay? way) {
    if (way != null && !way.one.isFinite) return;
    _keep(server, (known) => known.copy(way: () => way));
  }

  /// Whether [server] is known to have the [habit].
  bool has(String server, ServerHabit habit) =>
      _of(server)?.habits.contains(habit) ?? false;

  /// The one of [ServerHabit.ofNames] that [server] is known to have.
  ServerHabit? habitOfNames(String server) =>
      ServerHabit.ofNames.where((habit) => has(server, habit)).firstOrNull;

  /// When a check has asked a server under both kinds of names. That is for whoever
  /// asks there next, and is never written down.
  final Map<String, DateTime> _triedNames = {};
  static const Duration _namesHold = Duration(minutes: 1);

  /// A check has asked [server] under both kinds of names by now.
  void triedNames(String server) {
    final now = clock.now();
    _triedNames
      ..removeWhere((_, at) => now.difference(at).abs() >= _namesHold)
      ..[server] = now;
  }

  /// Whether that was within the last minute: whoever asks now does so once, under
  /// the name that [server] lets in, or the source's own where it lets in none.
  bool hasTriedNames(String server) {
    final at = _triedNames[server];
    return at != null && clock.now().difference(at).abs() < _namesHold;
  }

  /// A [HabitFound]. Of [ServerHabit.ofNames] the new one takes the other's
  /// place.
  void keepHabit(String server, ServerHabit habit, {required bool isSo}) =>
      _keep(
        server,
        (known) => known.copy(
          habits: {
            for (final other in known.habits)
              if (other != habit &&
                  !(isSo && ServerHabit.ofNames.containsAll({habit, other})))
                other,
            if (isSo) habit,
          },
        ),
      );

  /// All that is known of servers' habits.
  ServerHabits get habits {
    final now = clock.now();
    return {
      for (final MapEntry(:key, value: known) in _kept.entries)
        if (known.habits.isNotEmpty && !known.isOver(now)) key: known.habits,
    };
  }

  /// Why films from [server] go through the app's proxy.
  ProxyReason? proxiedFor(String server) => _of(server)?.proxied;

  void keepProxied(String server, ProxyReason reason) =>
      _keep(server, (known) => known.copy(proxied: reason));

  _Known? _of(String server) {
    final known = _kept[serverKeyOf(server)];
    return known == null || known.isOver(clock.now()) ? null : known;
  }

  void _keep(String server, _Known Function(_Known known) change) {
    final key = serverKeyOf(server);
    final before = _of(server);
    final after = change(before ?? _Known(seen: clock.now()));
    if (before != null ? after == before : after.saysNothing) return;
    _kept.remove(key);
    if (!after.saysNothing) _kept[key] = after;
    while (_kept.length > most) {
      _kept.remove(_kept.keys.first);
    }
    unawaited(
      _preferences
          .set(
            PrefKeys.playerKnownServers,
            _kept.isEmpty ? null : jsonEncode(_kept),
          )
          // What isn't written down is found out again.
          .onError((_, _) {}),
    );
  }

  Map<String, _Known> _read() {
    final written = _preferences.peek(PrefKeys.playerKnownServers);
    if (written == null) return {};
    final now = clock.now();
    try {
      return {
        if (jsonDecode(written) case final Map<String, Object?> all)
          for (final MapEntry(:key, :value) in all.entries)
            if (_Known.read(value) case final known? when !known.isOver(now))
              key: known,
      };
    } on FormatException {
      return {};
    }
  }
}

/// What is known of one server, since [seen].
final class _Known {
  const _Known({
    required this.seen,
    this.way,
    this.habits = const {},
    this.proxied,
  });

  static _Known? read(Object? json) => switch (json) {
    {'seen': final int seen} && final Map<String, Object?> all
        when seen.abs() <= _latest =>
      _Known(
        seen: DateTime.fromMillisecondsSinceEpoch(seen),
        way: switch (all['way']) {
          {'pieces': final bool inPieces, 'one': final num one} &&
              final Map<String, Object?> way =>
            SlowWay(
              inPieces: inPieces,
              one: one.toDouble(),
              need: switch (way['need']) {
                final num need => need.toDouble(),
                _ => null,
              },
              start: switch (way['start']) {
                final int start => Duration(milliseconds: start),
                _ => null,
              },
            ),
          _ => null,
        },
        habits: {
          if (all['habits'] case final List<Object?> names)
            for (final habit in ServerHabit.values)
              if (names.contains(habit.name)) habit,
        },
        proxied: _kept
            .where((reason) => reason.name == all['proxy'])
            .firstOrNull,
      ),
    _ => null,
  };

  /// The last moment a [DateTime] can hold, in milliseconds.
  static const int _latest = 8640000000000000;

  /// What an engine doesn't learn within a week. That a source needs its cookies
  /// may only be so today, and all other reasons are found without a failed
  /// try.
  static const List<ProxyReason> _kept = [ProxyReason.tls];

  final DateTime seen;
  final SlowWay? way;
  final Set<ServerHabit> habits;
  final ProxyReason? proxied;

  bool get saysNothing => way == null && habits.isEmpty && proxied == null;

  /// Also for a clock that was wrong when it was seen, and is right now.
  bool isOver(DateTime now) => now.difference(seen).abs() >= KnownServers.holds;

  /// It counts from now on when something is added, and as before when
  /// something goes.
  _Known copy({
    SlowWay? Function()? way,
    Set<ServerHabit>? habits,
    ProxyReason? proxied,
  }) {
    final next = _Known(
      seen: seen,
      way: way == null ? this.way : way(),
      habits: habits ?? this.habits,
      proxied: _kept.contains(proxied) ? proxied : this.proxied,
    );
    return next == this || next.saysLessThan(this)
        ? next
        : _Known(
            seen: clock.now(),
            way: next.way,
            habits: next.habits,
            proxied: next.proxied,
          );
  }

  bool saysLessThan(_Known other) =>
      (way == null || way == other.way) &&
      other.habits.containsAll(habits) &&
      (proxied == null || proxied == other.proxied);

  Map<String, Object?> toJson() => {
    'seen': seen.millisecondsSinceEpoch,
    if (way case final way?)
      'way': {
        'pieces': way.inPieces,
        'one': way.one,
        'need': ?way.need,
        'start': ?way.start?.inMilliseconds,
      },
    if (habits.isNotEmpty) 'habits': [for (final one in habits) one.name],
    if (proxied case final proxied?) 'proxy': proxied.name,
  };

  @override
  bool operator ==(Object other) =>
      other is _Known &&
      other.way == way &&
      setEquals(other.habits, habits) &&
      other.proxied == proxied;

  @override
  int get hashCode =>
      Object.hash(way, Object.hashAllUnordered(habits), proxied);
}
