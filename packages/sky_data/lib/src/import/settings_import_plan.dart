import 'dart:convert';

import 'package:meta/meta.dart';

import 'v2_settings_keys.dart';

// The reasons a key is dropped. They become import notes, so they are short and
// stable, and none of them ever holds a value: the box can hold tokens and
// passwords, and a parser's own message (a FormatException quotes its source)
// would leak them.
const String _keyNotText = 'key is not a string';
const String _nullValue = 'null value';
const String _unsupportedType = 'unsupported value type';
const String _notFinite = 'not a finite number';
const String _deadKey = 'dead key, nothing reads it';
const String _oldPlayerOnly = 'chosen for v2\'s player, not taken over';
const String _nobodysChoice = 'v2\'s default, which nobody chose';
const String _importerMarker = 'the importer\'s own marker';
const String _emptySecret = 'empty secret';
const String _secretNotText = 'secret is not a string';
const String _notAList = 'not a list';
const String _overridesNotText = 'overrides are not a string';
const String _overridesMalformed = 'overrides are not valid JSON';
const String _overridesNotObject = 'overrides are not a JSON object';
const String _outboxNotText = 'outbox is not a string';

/// What v2's `settings_box` holds, sorted into the homes it has in v3.
///
/// **It holds secrets**: [secrets] has the plaintext values of tokens and
/// passwords. Nothing here has a `toString`, so printing a plan shows nothing of
/// them; do not build a string from one.
///
/// The collections cannot be modified.
@immutable
class SettingsImportPlan {
  /// A plan with these contents. [planSettingsImport] makes the real ones.
  SettingsImportPlan({
    required Map<String, Object> preferences,
    required Map<String, String> secrets,
    required List<String> searchHistory,
    required Map<String, bool> episodeWatchOverrides,
    required this.trackerOutbox,
    required Map<String, String> dropped,
  }) : preferences = Map.unmodifiable(preferences),
       secrets = Map.unmodifiable(secrets),
       searchHistory = List.unmodifiable(searchHistory),
       episodeWatchOverrides = Map.unmodifiable(episodeWatchOverrides),
       dropped = Map.unmodifiable(dropped);

  /// The preferences, in the box's order: the name v2 used, and the value with
  /// the type v2 stored. Each value is a `String`, `bool`, `int`, finite
  /// `double`, or a `List<String>`.
  final Map<String, Object> preferences;

  /// The plaintext values of [SecureKeys] that the box held, to move into the
  /// secure store. Each value is a non-empty string.
  final Map<String, String> secrets;

  /// The recent searches, newest first, as the box had them. Only the strings
  /// of the stored list are here; the store trims and de-duplicates.
  final List<String> searchHistory;

  /// The episode-watch marks: an episode's key, and whether it is marked
  /// watched. Empty when the box held none that could be read.
  final Map<String, bool> episodeWatchOverrides;

  /// The tracker sync outbox, the JSON text v2 kept, or null when the box had
  /// none. The outbox owns its format, so the text is not read.
  final String? trackerOutbox;

  /// The keys that did not come over, or not whole, and why: the key (a
  /// non-string key as its text), and a short reason that never holds a value.
  /// The overrides key is here when its string could not be read, and the marks
  /// are then empty.
  final Map<String, String> dropped;
}

/// Sorts the entries of v2's `settings_box` into a [SettingsImportPlan], in one
/// pass.
///
/// **Preferences.** A value keeps its exact type: a `String`, `bool`, `int` or
/// `double` as it is (a double stays a double, so 26.0 is not 26), and a list
/// whose items are all strings as a `List<String>`. Nothing is clamped,
/// defaulted or converted to the type its key's table row declares: v2's
/// clamps live in its readers, and the adapters over `Preferences` still apply
/// them. Keys that v3 has no name for, and `custom_base_url_<package>`, are
/// copied the same way. A value that is null (v2 stored one for a cleared
/// choice, and it reads as absent), a map, a list of anything but strings, or
/// a double JSON cannot hold (NaN, infinity: the desktop backends write the
/// whole store as JSON, so one would stop every later write) is dropped.
///
/// **Secrets.** A [SecureKeys] key moves to [SettingsImportPlan.secrets] only
/// when it holds a non-empty string, as v2's `SecureTokenStorage.read` moved
/// only a non-empty legacy value. Any other value is dropped, and never kept as
/// a preference.
///
/// **Search history.** The strings of a list, in stored order, as v2's
/// `getSearchHistory` read it. Anything but a list is dropped.
///
/// **Episode-watch overrides.** A string holding a JSON object, read as v2's
/// `StorageService._readEpisodeWatchOverrides` reads it: each key as text,
/// each mark `value == true`. An empty string is no marks. A string that is
/// not valid JSON, JSON that is not an object, or a value that is not a string
/// is no marks, and is noted in [SettingsImportPlan.dropped].
///
/// **Outbox.** A string is kept whole; anything else is dropped.
///
/// **Dropped.** The dead keys ([V2SettingsKeys.dead]), what was chosen for v2's
/// player alone ([V2SettingsKeys.oldPlayerOnly]) and the importer's marker are
/// dropped whatever they hold; a key that is not a string is dropped. So is a
/// default that v2 stored by itself ([V2SettingsKeys.notChosen]).
///
/// It is a pure function of the box: it does no I/O, reads no clock, and does
/// not change the box. Decoding a large overrides string takes milliseconds
/// (v2 never pruned the marks), so call it in the isolate that parsed the box.
SettingsImportPlan planSettingsImport(Map<Object, Object?> settingsBox) {
  final builder = _PlanBuilder();
  for (final entry in settingsBox.entries) {
    builder.add(entry.key, entry.value);
  }
  return builder.build();
}

/// The plan as it fills up. One per [planSettingsImport] call.
final class _PlanBuilder {
  final Map<String, Object> _preferences = {};
  final Map<String, String> _secrets = {};
  final Map<String, String> _dropped = {};
  List<String> _searchHistory = const [];
  Map<String, bool> _overrides = const {};
  String? _outbox;

  SettingsImportPlan build() {
    for (final key in V2SettingsKeys.notChosen(_preferences)) {
      _preferences.remove(key);
      _dropped[key] = _nobodysChoice;
    }
    return SettingsImportPlan(
      preferences: _preferences,
      secrets: _secrets,
      searchHistory: _searchHistory,
      episodeWatchOverrides: _overrides,
      trackerOutbox: _outbox,
      dropped: _dropped,
    );
  }

  /// Puts the entry where it belongs, or notes why it was dropped.
  void add(Object key, Object? value) {
    if (key is! String) {
      _dropped['$key'] = _keyNotText;
      return;
    }
    final home = V2SettingsKeys.homeOf(key);
    if (home == V2KeyHome.dropped) {
      _dropped[key] = V2SettingsKeys.dead.contains(key)
          ? _deadKey
          : V2SettingsKeys.oldPlayerOnly.contains(key)
          ? _oldPlayerOnly
          : _importerMarker;
      return;
    }
    if (value == null) {
      _dropped[key] = _nullValue;
      return;
    }
    final reason = switch (home) {
      V2KeyHome.preference => _keepPreference(key, value),
      V2KeyHome.secure => _keepSecret(key, value),
      V2KeyHome.searchHistory => _keepSearchHistory(value),
      V2KeyHome.episodeWatchOverrides => _keepOverrides(value),
      V2KeyHome.trackerOutbox => _keepOutbox(value),
      V2KeyHome.dropped => null, // Settled above.
    };
    if (reason != null) _dropped[key] = reason;
  }

  // Each of these returns why it kept nothing, or null when it kept the value.

  String? _keepPreference(String key, Object value) {
    if (value is String || value is bool || value is int) {
      _preferences[key] = value;
    } else if (value is double) {
      if (!value.isFinite) return _notFinite;
      _preferences[key] = value;
    } else if (value is List && value.every((item) => item is String)) {
      _preferences[key] = List<String>.unmodifiable(value.cast<String>());
    } else {
      return _unsupportedType;
    }
    return null;
  }

  String? _keepSecret(String key, Object value) {
    if (value is! String) return _secretNotText;
    if (value.isEmpty) return _emptySecret;
    _secrets[key] = value;
    return null;
  }

  String? _keepSearchHistory(Object value) {
    if (value is! List) return _notAList;
    _searchHistory = [
      for (final item in value)
        if (item is String) item,
    ];
    return null;
  }

  String? _keepOverrides(Object value) {
    if (value is! String) return _overridesNotText;
    // v2 took an empty string for no marks, and so does this.
    if (value.isEmpty) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(value);
    } catch (_) {
      return _overridesMalformed;
    }
    if (decoded is! Map) return _overridesNotObject;
    _overrides = {
      for (final mark in decoded.entries) '${mark.key}': mark.value == true,
    };
    return null;
  }

  String? _keepOutbox(Object value) {
    if (value is! String) return _outboxNotText;
    _outbox = value;
    return null;
  }
}
