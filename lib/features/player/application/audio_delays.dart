import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;

import '../../../core/utils/stream_quality_sorter.dart' show qualityBadgeLabel;
import '../domain/source_row_status.dart' show sourceProvider;

/// The delays that people gave the sound, so that a film they put right once is
/// right the next time: [most] of them, each for a title from one provider in
/// one quality. What a link calls itself often names the episode or the size of
/// its file, and the next episode's sound is as late as this one's.
///
/// Each is kept under a short hash of the three. An address can hold what nobody
/// else may read, so none is written down.
final class AudioDelays {
  AudioDelays(this._preferences);

  /// How many are kept. The one that was set longest ago goes first.
  static const int most = 200;

  /// How long to wait for another step before writing: a key that stays down
  /// brings several in a second.
  static const Duration _calm = Duration(seconds: 1);

  final Preferences _preferences;

  /// In milliseconds, the one that was set last at the end.
  late final Map<String, int> _kept = _read();
  Timer? _writing;

  /// What the sound of [title] from links like [link] was given, else none.
  Duration of(String title, StreamResult link) =>
      Duration(milliseconds: _kept[_keyOf(title, link)] ?? 0);

  void keep(String title, StreamResult link, Duration delay) {
    final key = _keyOf(title, link);
    final before = _kept.remove(key);
    if (delay != Duration.zero) {
      _kept[key] = delay.inMilliseconds;
    } else if (before == null) {
      return;
    }
    if (_kept.length > most) _kept.remove(_kept.keys.first);
    _writing?.cancel();
    _writing = Timer(_calm, close);
  }

  /// Writes at once what was to be written soon.
  void close() {
    if (_writing == null) return;
    _writing!.cancel();
    _writing = null;
    unawaited(
      _preferences
          .set(
            PrefKeys.playerAudioDelays,
            _kept.isEmpty ? null : jsonEncode(_kept),
          )
          // One that isn't written down is asked for again, and no more.
          .onError((_, _) {}),
    );
  }

  Map<String, int> _read() {
    final written = _preferences.peek(PrefKeys.playerAudioDelays);
    if (written == null) return {};
    try {
      return {
        if (jsonDecode(written) case final Map<String, Object?> all)
          for (final MapEntry(:key, :value) in all.entries)
            if (value is int) key: value,
      };
    } on FormatException {
      return {};
    }
  }

  static String _keyOf(String title, StreamResult link) {
    final from = sourceProvider(link) ?? link.source;
    return sha256
        .convert(utf8.encode('$title\n$from\n${qualityBadgeLabel(link)}'))
        .toString()
        .substring(0, 16);
  }
}
