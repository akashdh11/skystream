import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;

/// The titles that turned out to be channels, though their source calls them
/// films: an engine can need minutes to be sure of that, and the next time it
/// is known from the start.
///
/// By the title and not by its link, for the links of many channels are others
/// each time. Each one is kept under short hashes. They tell of what somebody has
/// watched all the same: nothing is kept while the watch history isn't, and each
/// goes with its title's row there ([titlesGone]).
final class KnownChannels {
  KnownChannels(this._preferences);

  /// Since it was live last.
  static const Duration holds = Duration(days: 30);

  /// How many are kept. The one that was seen longest ago goes first.
  static const int most = 200;

  final Preferences _preferences;

  /// Whether what the title [titleUrl] has at [address] was live. The two are the
  /// same where the title has no episodes.
  bool has(String titleUrl, String address) {
    final (kept, areOver) = _read();
    if (areOver) _write(kept);
    return kept.containsKey(_keyOf(titleUrl, address));
  }

  /// It is live.
  void keep(String titleUrl, String address) {
    if (!_preferences.peek(PrefKeys.watchHistoryEnabled)) return;
    final key = _keyOf(titleUrl, address);
    final (kept, _) = _read();
    kept
      ..remove(key)
      ..[key] = clock.now().millisecondsSinceEpoch;
    while (kept.length > most) {
      kept.remove(kept.keys.first);
    }
    _write(kept);
  }

  /// It is a film after all, or was an event that is over.
  void forget(String titleUrl, String address) {
    final (kept, _) = _read();
    if (kept.remove(_keyOf(titleUrl, address)) != null) _write(kept);
  }

  /// The history has no row of [titles] any more, or, with null, none at all.
  void titlesGone(Iterable<String>? titles) {
    if (_preferences.peek(PrefKeys.playerKnownChannels) == null) return;
    if (titles == null) return _write(const {});
    final gone = {for (final title in titles) _shortOf(title)};
    final (kept, areOver) = _read();
    final before = kept.length;
    kept.removeWhere((key, _) => gone.contains(key.split('.').first));
    if (areOver || kept.length < before) _write(kept);
  }

  void _write(Map<String, int> kept) => unawaited(
    _preferences
        .set(
          PrefKeys.playerKnownChannels,
          kept.isEmpty ? null : jsonEncode(kept),
        )
        // What isn't written down is found out again.
        .onError((_, _) {}),
  );

  /// When each was live last, in milliseconds, the last one at the end, and
  /// whether there were some whose time is over.
  (Map<String, int>, bool) _read() {
    final written = _preferences.peek(PrefKeys.playerKnownChannels);
    if (written == null) return ({}, false);
    try {
      if (jsonDecode(written) case final Map<String, Object?> all) {
        final kept = {
          for (final MapEntry(:key, :value) in all.entries)
            if (value is int && !_isOver(value)) key: value,
        };
        return (kept, kept.length < all.length);
      }
    } on FormatException {
      // As if nothing was there.
    }
    return ({}, false);
  }

  /// Also for a clock that was wrong when it was seen, and is right now.
  static bool _isOver(int seen) =>
      (clock.now().millisecondsSinceEpoch - seen).abs() >= holds.inMilliseconds;

  static String _keyOf(String titleUrl, String address) =>
      '${_shortOf(titleUrl)}.${_shortOf(address)}';

  static String _shortOf(String address) =>
      sha256.convert(utf8.encode(address)).toString().substring(0, 16);
}
