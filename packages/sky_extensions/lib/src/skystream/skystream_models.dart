/// v2's models of what a SkyStream plugin declares (plan 2D-12): its
/// sub-providers and its settings, ported from
/// `lib/core/extensions/models/extension_plugin.dart` (`PluginSubProvider`,
/// `PluginSettingDefinition`, `PluginSettingOption` and `PluginSettingType`)
/// with their fields and defaults.
library;

import 'dart:convert';

import 'package:meta/meta.dart';

/// A list of sub-providers as v2 read one, in a manifest
/// (`ExtensionPlugin.fromJson`) and from `getProviders()` alike: the entries
/// that are objects, read by [SkyStreamSubProvider.fromJson], without those
/// whose id is empty. A field of the wrong type throws a [TypeError], as v2's
/// casts did. The one parse of such a list: the manifest's, the plugin's
/// answer, and the runtime's cache read it. Nobody looks at more than
/// [kSkyStreamMaxProviders] entries: each is a source of its own, asked in every
/// search.
List<SkyStreamSubProvider> parseSkyStreamSubProviders(List<dynamic> raw) => [
  for (final entry
      in raw.take(kSkyStreamMaxProviders).whereType<Map<dynamic, dynamic>>())
    SkyStreamSubProvider.fromJson(Map<String, dynamic>.from(entry)),
].where((sub) => sub.id.isNotEmpty).toList();

/// A sub-provider of a plugin (v2's `PluginSubProvider`): one of the feeds it
/// serves from one script, each a namespace of its own.
@immutable
final class SkyStreamSubProvider {
  const SkyStreamSubProvider({
    required this.id,
    required this.name,
    this.baseUrl,
  });

  /// v2's `PluginSubProvider.fromJson`, with its fields and defaults. A field
  /// of the wrong type throws, as v2's casts did.
  factory SkyStreamSubProvider.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['baseUrl'] as String?;
    return SkyStreamSubProvider(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? json['id'] as String? ?? '',
      baseUrl: (rawUrl != null && rawUrl.isNotEmpty) ? rawUrl : null,
    );
  }

  final String id;
  final String name;

  /// Its own base URL, or null, when its script finds one itself through
  /// `manifest.providerId`.
  final String? baseUrl;

  /// What [SkyStreamSubProvider.fromJson] reads back.
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'baseUrl': baseUrl};

  @override
  bool operator ==(Object other) =>
      other is SkyStreamSubProvider &&
      other.id == id &&
      other.name == name &&
      other.baseUrl == baseUrl;

  @override
  int get hashCode => Object.hash(id, name, baseUrl);

  @override
  String toString() => 'SkyStreamSubProvider($id)';
}

/// The kinds of setting a plugin can declare (v2's `PluginSettingType`).
enum SkyStreamSettingType { toggle, toggleGroup, select, text, url }

/// The longest key, title, description and label of a setting, and the longest
/// value of an option and default, in UTF-16 code units. A longer title,
/// description, label or default is cut; an entry with a longer key goes, and
/// so does an option with a longer value, since cut it would be another one.
const int kSkyStreamMaxKey = 256;
const int kSkyStreamMaxTitle = 200;
const int kSkyStreamMaxDescription = 1000;
const int kSkyStreamMaxValue = 4000;

/// The most providers read of one list: a manifest's or a script's. v2 had no
/// limit; none that is known comes near it.
const int kSkyStreamMaxProviders = 500;

/// The most settings read of one list: a manifest's or a script's.
const int kSkyStreamMaxSettings = 100;

/// The most options read of one setting, as v2 read them.
const int kSkyStreamMaxOptions = 100;

/// What stands before a provider's id in the preference that says whether the
/// provider is on (`ExtensionDataStore.providersOff`).
const String kSkyStreamProviderSwitch = '_provider_enabled_';

/// What the runtime's own keys among a plugin's preferences start with.
const String kSkyStreamOwnKeys = '_skystream_';

/// The settings in [raw], a manifest's `settings` or what a script's
/// `getSettings()` gave, in their order. Of the first [kSkyStreamMaxSettings]
/// entries, those that can be read stay ([SkyStreamField.read]), and nobody
/// looks at the rest, as in v2. What is no list has none.
List<SkyStreamField> readSkyStreamFields(Object? raw) {
  if (raw is! List) return const [];
  return List.unmodifiable([
    for (final entry in raw.take(kSkyStreamMaxSettings))
      ?SkyStreamField.read(entry),
  ]);
}

/// One choice of a setting (v2's `PluginSettingOption`).
@immutable
final class SkyStreamSettingOption {
  const SkyStreamSettingOption({
    required this.label,
    required this.value,
    this.description,
    this.icon,
    this.defaultValue = 'false',
  });

  /// v2's `PluginSettingOption.fromJson`: an object, or a bare value that is
  /// its own label. Its texts are cut, and one that is no text, number or
  /// boolean counts as missing.
  factory SkyStreamSettingOption.fromJson(Object? raw) {
    if (raw is! Map) {
      final value = _textOf(raw) ?? '';
      return SkyStreamSettingOption(
        label: cutSkyStreamText(value, kSkyStreamMaxTitle),
        value: value,
      );
    }
    final value = _textOf(raw['value']) ?? _textOf(raw['id']) ?? '';
    final label = _textOf(raw['label']) ?? _textOf(raw['name']) ?? value;
    final description = _textOf(raw['description']);
    return SkyStreamSettingOption(
      label: cutSkyStreamText(label, kSkyStreamMaxTitle),
      value: value,
      description: description == null
          ? null
          : cutSkyStreamText(description, kSkyStreamMaxDescription),
      icon: switch (_textOf(raw['icon'])) {
        final String icon => cutSkyStreamText(icon, kSkyStreamMaxTitle),
        null => null,
      },
      defaultValue: cutSkyStreamText(
        _textOf(raw['defaultValue']) ??
            _textOf(raw['default']) ??
            _textOf(raw['enabled']) ??
            'false',
        kSkyStreamMaxTitle,
      ),
    );
  }

  final String label;
  final String value;
  final String? description;
  final String? icon;
  final String defaultValue;

  bool get defaultBool => _isOn(defaultValue);
}

/// One thing a plugin can be set to: an entry of its manifest's `settings`, or
/// of what its script's `getSettings()` gives (v2's `PluginSettingDefinition`).
///
/// Its values are the person's, and a [secret] one is a password: nothing here
/// holds one, and [toString] names the type alone.
@immutable
final class SkyStreamField {
  const SkyStreamField({
    required this.key,
    required this.title,
    required this.type,
    this.description,
    this.defaultValue = '',
    this.options = const [],
    this.reloadOnChange = true,
    this.isBaseUrl = false,
    this.isPassword = false,
  });

  /// v2's `PluginSettingDefinition.fromJson`, with its fields and defaults,
  /// read leniently: a text is cut, one that is no text, number or boolean
  /// counts as missing, and options that are no list are none.
  factory SkyStreamField.fromJson(Map<dynamic, dynamic> json) {
    final key = (_textOf(json['key']) ?? _textOf(json['id']) ?? '').trim();
    final declared = (_textOf(json['type']) ?? 'text').trim().toLowerCase();
    final type = switch (declared) {
      'bool' ||
      'boolean' ||
      'switch' ||
      'toggle' => SkyStreamSettingType.toggle,
      'select' || 'dropdown' || 'list' => SkyStreamSettingType.select,
      'toggle_group' ||
      'togglegroup' ||
      'multi_toggle' ||
      'multitoggle' ||
      'switch_group' => SkyStreamSettingType.toggleGroup,
      'url' || 'domain' => SkyStreamSettingType.url,
      _ => SkyStreamSettingType.text,
    };
    final Object? rawDefault =
        json['defaultValue'] ?? json['default'] ?? json['value'] ?? '';
    final description = _textOf(json['description'])?.trim() ?? '';
    final Object? rawOptions = json['options'];
    final Object? reloadValue = json['reloadOnChange'];
    final Object? baseUrlValue = json['isBaseUrl'] ?? json['baseUrl'];
    return SkyStreamField(
      key: key,
      title: cutSkyStreamText(
        _textOf(json['title']) ?? _textOf(json['name']) ?? key,
        kSkyStreamMaxTitle,
      ),
      description: description.isEmpty
          ? null
          : cutSkyStreamText(description, kSkyStreamMaxDescription),
      type: type,
      defaultValue: cutSkyStreamText(
        rawDefault is Map || rawDefault is List
            ? jsonEncode(rawDefault)
            : '$rawDefault',
        kSkyStreamMaxValue,
      ),
      options: rawOptions is! List
          ? const []
          : List.unmodifiable(
              rawOptions
                  .take(kSkyStreamMaxOptions)
                  .map(SkyStreamSettingOption.fromJson)
                  .where(
                    (option) =>
                        option.value.isNotEmpty &&
                        option.value.length <= kSkyStreamMaxValue,
                  ),
            ),
      reloadOnChange: reloadValue is bool ? reloadValue : true,
      isBaseUrl: baseUrlValue == true || key == 'base_url' || key == 'baseUrl',
      isPassword: looksLikeSkyStreamSecret(declared),
    );
  }

  /// [raw] as a setting, or null when it can't be one:
  /// - it is no object, or its default is one no JSON holds;
  /// - its key is missing or too long, or no key a plugin can have a setting
  ///   under: one that starts with a colon would be in the plugin's own
  ///   storage, a provider's switch ([kSkyStreamProviderSwitch]) has its own
  ///   place in the form, and [kSkyStreamOwnKeys] are the runtime's;
  /// - it is a choice, or a group of switches, with nothing to choose.
  static SkyStreamField? read(Object? raw) {
    if (raw is! Map) return null;
    final SkyStreamField field;
    try {
      field = SkyStreamField.fromJson(raw);
    } on Object {
      return null;
    }
    final key = field.key;
    final chooses =
        field.type == SkyStreamSettingType.select ||
        field.type == SkyStreamSettingType.toggleGroup;
    if (key.isEmpty ||
        key.length > kSkyStreamMaxKey ||
        key.startsWith(':') ||
        key.startsWith(kSkyStreamProviderSwitch) ||
        key.startsWith(kSkyStreamOwnKeys) ||
        (chooses && field.options.isEmpty)) {
      return null;
    }
    return field;
  }

  final String key;
  final String title;
  final String? description;
  final SkyStreamSettingType type;
  final String defaultValue;
  final List<SkyStreamSettingOption> options;

  /// What v2 asked before it loaded a plugin again. Here every save counts:
  /// the values are a snapshot that the running script holds (6D-R3).
  final bool reloadOnChange;

  /// Whether it is the plugin's website address, and is kept as that: under
  /// its own name it does nothing (6D-R6).
  final bool isBaseUrl;

  /// Whether the plugin declares it as a password: v2 had no such type and
  /// drew a text field, which is what a plugin that wrote one got.
  final bool isPassword;

  bool get defaultBool => _isOn(defaultValue);

  /// Whether its value is the plugin's website address: marked or named as one
  /// ([isBaseUrl]), and of a type that can hold one.
  bool get isAddress =>
      isBaseUrl &&
      type != SkyStreamSettingType.toggle &&
      type != SkyStreamSettingType.toggleGroup;

  /// Whether it is drawn masked, and its value cut out of what the plugin says
  /// went wrong: a text declared as a password ([isPassword]), or whose key or
  /// title names one ([looksLikeSkyStreamSecret]; 6D-R5).
  bool get secret =>
      type == SkyStreamSettingType.text &&
      !isBaseUrl &&
      (isPassword ||
          looksLikeSkyStreamSecret(key) ||
          looksLikeSkyStreamSecret(title));

  /// Whether its value is one of those the plugin lists itself, or a yes or no,
  /// so that it can't be a password, whatever it is called.
  bool get listsItsValues =>
      type == SkyStreamSettingType.toggle ||
      type == SkyStreamSettingType.toggleGroup ||
      type == SkyStreamSettingType.select;

  /// What the form shows for [stored], the preference as it is kept, or null
  /// for none: the default for none, or the first option where the plugin offers
  /// no such one, and a switch as `true` or `false`. A choice that is stored
  /// shows as it is, also one the plugin offers no more: it is what the plugin
  /// reads.
  String shown(String? stored) {
    final value = stored ?? defaultValue;
    return switch (type) {
      SkyStreamSettingType.toggle => _isOn(value) ? 'true' : 'false',
      SkyStreamSettingType.toggleGroup => jsonEncode(switchesOf(value)),
      SkyStreamSettingType.select =>
        stored != null ||
                options.isEmpty ||
                options.any((option) => option.value == value)
            ? value
            : options.first.value,
      SkyStreamSettingType.text || SkyStreamSettingType.url => value,
    };
  }

  /// Which options of a group of switches [value], its preference's text, has
  /// on, by their values in their order: v2's JSON object of them, an option it
  /// doesn't name as the option's own default.
  Map<String, bool> switchesOf(String value) {
    Object? given;
    try {
      given = jsonDecode(value);
    } on FormatException {
      // Not v2's text: each option's own default.
    }
    return {
      for (final option in options)
        option.value: switch (given is Map ? given[option.value] : null) {
          final bool on => on,
          final Object text when _isOn('$text') => true,
          final Object text when _isOff('$text') => false,
          _ => option.defaultBool,
        },
    };
  }

  @override
  String toString() => 'SkyStreamField(${type.name})';
}

/// Whether [name], a setting's key or title, says that its value is a password
/// (6D-R5): one of its words is *password, passwd, pwd, passcode, passphrase,
/// token, secret, key, pin, cookie* or *auth*, or the plural of one. Words end
/// at a capital, a digit and whatever is no letter, so `apiKey` and
/// `user_password` are, and `keyboard` and `monkey` are not. `apikey`, which is
/// often written as one word, is one too.
bool looksLikeSkyStreamSecret(String name) => _word
    .allMatches(name)
    .map((word) => word[0]!.toLowerCase())
    .any(
      (word) =>
          _secretWords.contains(word) ||
          (word.endsWith('s') &&
              _secretWords.contains(word.substring(0, word.length - 1))),
    );

/// A run of capitals that ends a word (`API` of `APIKey`, `PIN` of `userPIN`),
/// or a word with its capital.
final RegExp _word = RegExp('[A-Z]+(?![a-z])|[A-Z]?[a-z]+');

const Set<String> _secretWords = {
  'password',
  'passwd',
  'pwd',
  'passcode',
  'passphrase',
  'token',
  'secret',
  'key',
  'apikey',
  'pin',
  'cookie',
  'auth',
};

/// [raw] as a text: a text, a number or a boolean. Null for anything else.
String? _textOf(Object? raw) => switch (raw) {
  final String text => text,
  num() || bool() => '$raw',
  _ => null,
};

/// [text], cut to [max] code units, never inside a surrogate pair.
String cutSkyStreamText(String text, int max) {
  if (text.length <= max) return text;
  final high = (text.codeUnitAt(max - 1) & 0xFC00) == 0xD800;
  return text.substring(0, high ? max - 1 : max);
}

/// v2's `defaultBool`: `true`, `1`, `yes` or `on`, in any case.
bool _isOn(String value) =>
    const {'true', '1', 'yes', 'on'}.contains(value.trim().toLowerCase());

/// What v2 read as off among a group's switches.
bool _isOff(String value) =>
    const {'false', '0', 'no', 'off'}.contains(value.trim().toLowerCase());
