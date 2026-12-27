/// What a SkyStream plugin can be set to, as one plain description, and what a
/// save of it writes (plan 6D, 6D-R2, R3 and R6). It draws nothing.
library;

import 'dart:convert';
import 'dart:math' show Random;

import 'package:meta/meta.dart';

import '../js/bridge/main_bridge.dart' show kSkyStreamSavedKey;
import '../model/extension_failure.dart';
import 'skystream_models.dart';

/// One website address a plugin lists (v2's `PluginDomain`), kept as listed.
@immutable
final class SkyStreamDomain {
  const SkyStreamDomain({required this.name, required this.url});

  /// The addresses in [raw], a manifest's `domains`: v2's objects with a text
  /// `url`, the first [_most] of them. The rest goes.
  static List<SkyStreamDomain> readAll(Object? raw) {
    if (raw is! List) return const [];
    return List.unmodifiable(
      raw
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (json) => switch ((json['url'], json['name'])) {
              (final String url, final Object? name)
                  when url.isNotEmpty && url.length <= kSkyStreamMaxValue =>
                SkyStreamDomain(
                  name: name is String && name.trim().isNotEmpty
                      ? cutSkyStreamText(name, kSkyStreamMaxTitle)
                      : url,
                  url: url,
                ),
              _ => null,
            },
          )
          .nonNulls
          .take(_most),
    );
  }

  static const int _most = 100;

  final String name;
  final String url;

  @override
  bool operator ==(Object other) =>
      other is SkyStreamDomain && other.name == name && other.url == url;

  @override
  int get hashCode => Object.hash(name, url);

  @override
  String toString() => 'SkyStreamDomain';
}

/// What a SkyStream plugin can be set to (6D-R2): the settings of its manifest
/// and of its script, the website addresses it lists, and the providers inside
/// it, each with a switch. It holds none of the person's values.
@immutable
final class SkyStreamForm {
  const SkyStreamForm({
    required this.version,
    this.fields = const [],
    this.domains = const [],
    this.providers = const [],
    this.ownAddress = '',
    this.hasOneProvider = false,
    this.makesProviders = false,
    this.complete = false,
    this.fault,
  });

  /// What [manifest] says, of the plugin at [version]: read leniently, so that
  /// one broken entry of a list goes and the rest stay. It never throws.
  factory SkyStreamForm.ofManifest(
    Map<String, Object?> manifest, {
    required int version,
  }) {
    final providers = manifest['providers'];
    return SkyStreamForm(
      version: version,
      fields: _merged(readSkyStreamFields(manifest['settings']), const []),
      domains: SkyStreamDomain.readAll(manifest['domains']),
      providers: providers is List ? _providersIn(providers) : const [],
      ownAddress: switch (manifest['baseUrl']) {
        final String url => url,
        _ => '',
      },
      hasOneProvider: providers is! List,
      makesProviders: providers is List && providers.isEmpty,
    );
  }

  /// What the manifest in [details] says, an installed row's own: for a plugin
  /// that isn't registered, since it is off or this start leaves extensions
  /// out, and whose script nobody asks. Details that can't be read give a form
  /// with nothing in it.
  factory SkyStreamForm.ofDetails(String? details) {
    try {
      final json = details == null ? null : jsonDecode(details);
      if (json is Map<String, Object?>) {
        return SkyStreamForm.ofManifest(
          json,
          version: switch (json['version']) {
            final int version => version,
            _ => 1,
          },
        );
      }
    } on FormatException {
      // No details: nothing is known.
    }
    return const SkyStreamForm(version: 0);
  }

  /// The plugin's version, whose answer this is.
  final int version;

  /// Its settings, each key once: the manifest's in their order, each as the
  /// script has it where both name it, then what the script adds.
  final List<SkyStreamField> fields;

  /// The addresses its manifest lists. They are offered where [addressApplies].
  final List<SkyStreamDomain> domains;

  /// The providers inside it, each with a switch: every id once, as it is
  /// written, so also two that differ only where a namespace writes `_`. Empty
  /// for a plugin that is one provider, and for one that makes its list itself
  /// until that is known.
  final List<SkyStreamSubProvider> providers;

  /// The address its manifest has: the extension's own. Empty for none.
  final String ownAddress;

  /// Whether it is one provider, and no list of them.
  final bool hasOneProvider;

  /// Whether its script makes its list of providers (`"providers": []`).
  final bool makesProviders;

  /// Whether all the script has to say is in it, its settings and the list of
  /// providers it makes: else some is still to come, failed ([fault]), or is not
  /// asked for.
  final bool complete;

  /// Why some of the script's part is missing. The passwords the plugin keeps
  /// are cut out of its text.
  final ExtensionFailure? fault;

  /// Whether a choice of the website address does something (6D-R6): with one
  /// provider, a list of addresses, and no setting of its own for it.
  bool get addressApplies =>
      hasOneProvider &&
      domains.isNotEmpty &&
      !fields.any((field) => field.isAddress);

  /// Whether there is nothing to set, as far as this says.
  bool get isEmpty => fields.isEmpty && providers.isEmpty && !addressApplies;

  /// This form with what the script answered: its settings, [script], and,
  /// when given, the list of [providers] it made. What is here stays in its
  /// place, and what the script adds comes after it. It is not [complete] while
  /// that list is still to come.
  SkyStreamForm withScript(
    List<SkyStreamField> script, {
    List<SkyStreamSubProvider>? providers,
    bool complete = true,
  }) => _copy(
    fields: _merged(fields, script),
    providers: providers,
    complete: complete,
  );

  /// This form, whose script's part is missing for [fault].
  SkyStreamForm withFault(ExtensionFailure fault) => _copy(fault: fault);

  /// This form with the list of [providers] the plugin made.
  SkyStreamForm withProviders(List<SkyStreamSubProvider> providers) =>
      _copy(providers: providers);

  SkyStreamForm _copy({
    List<SkyStreamField>? fields,
    List<SkyStreamSubProvider>? providers,
    bool? complete,
    ExtensionFailure? fault,
  }) => SkyStreamForm(
    version: version,
    fields: fields ?? this.fields,
    domains: domains,
    providers: providers == null ? this.providers : _switched(providers),
    ownAddress: ownAddress,
    hasOneProvider: hasOneProvider,
    makesProviders: makesProviders,
    complete: complete ?? this.complete,
    fault: fault ?? this.fault,
  );

  static List<SkyStreamField> _merged(
    List<SkyStreamField> manifest,
    List<SkyStreamField> script,
  ) {
    // A key keeps the place it has, whoever gives its setting last.
    final fields = <String, SkyStreamField>{};
    for (final field in [...manifest, ...script]) {
      fields[field.key] = field;
    }
    return List.unmodifiable(fields.values);
  }

  /// [raw]'s entries that can be read, as providers with a switch.
  static List<SkyStreamSubProvider> _providersIn(List<Object?> raw) {
    final providers = <SkyStreamSubProvider>[];
    for (final entry in raw.take(kSkyStreamMaxProviders)) {
      try {
        providers.addAll(parseSkyStreamSubProviders([entry]));
      } on TypeError {
        // One broken entry.
      }
    }
    return _switched(providers);
  }

  static List<SkyStreamSubProvider> _switched(
    List<SkyStreamSubProvider> providers,
  ) {
    final byId = <String, SkyStreamSubProvider>{};
    for (final provider in providers) {
      // Names of the plugin's own namespaces, which are never listed.
      if (provider.id == 'settings' || provider.id == 'bootstrap') continue;
      byId[provider.id] = SkyStreamSubProvider(
        id: provider.id,
        name: cutSkyStreamText(provider.name, kSkyStreamMaxTitle),
        baseUrl: provider.baseUrl,
      );
    }
    return List.unmodifiable(byId.values);
  }

  @override
  String toString() =>
      'SkyStreamForm(v$version, ${fields.length} fields, '
      '${domains.length} addresses, ${providers.length} providers, '
      '${complete ? 'complete' : 'without the script'}'
      '${fault == null ? '' : ', ${fault!.kind}'})';
}

/// What a person changed in a form: a field's text by its key, a provider's
/// switch by its id, and the website address, null for the extension's own.
/// Only what was touched is in it.
@immutable
final class SkyStreamFormEdits {
  const SkyStreamFormEdits({
    this.fields = const {},
    this.providers = const {},
    this.address,
  });

  final Map<String, String> fields;
  final Map<String, bool> providers;
  final ({String? url})? address;

  /// How many, never what.
  @override
  String toString() =>
      'SkyStreamFormEdits(${fields.length} fields, '
      '${providers.length} providers${address == null ? '' : ', the address'})';
}

/// What a save writes (`ExtensionDataStore.saveForm`): [values] by the
/// plugin's own keys, and [address] only when it changed.
@immutable
final class SkyStreamFormSave {
  const SkyStreamFormSave({required this.values, this.address});

  final Map<String, String?> values;
  final ({String? url})? address;

  /// Whether nothing changed, so that nothing is to be saved.
  bool get isEmpty => values.isEmpty && address == null;

  @override
  String toString() =>
      'SkyStreamFormSave(${values.length} values'
      '${address == null ? '' : ', the address'})';
}

/// What a plugin was set to as its form opened: its [preferences] by its own
/// keys, and the person's website [address] for it, null for the extension's
/// own. They hold passwords.
@immutable
final class SkyStreamFormValues {
  const SkyStreamFormValues({
    required this.preferences,
    this.address,
    this.hands = 0,
  });

  final Map<String, String> preferences;
  final String? address;

  /// How often the settings had changed hands as these were read
  /// (`ExtensionDataStore.handsOf`): what is changed of them is not for the
  /// address that has them once that is another number.
  final int hands;

  /// What [field] of [form] shows ([SkyStreamField.shown]). An address field
  /// shows the website address, whatever it lists.
  String of(SkyStreamForm form, SkyStreamField field) {
    if (!field.isAddress) return field.shown(preferences[field.key]);
    return address ??
        (field.defaultValue.isEmpty ? form.ownAddress : field.defaultValue);
  }

  /// Whether the provider [id] inside the plugin is on: v2's reading, in which
  /// only a missing switch and `true` are.
  bool isOn(String id) =>
      (preferences['$kSkyStreamProviderSwitch$id'] ?? 'true') == 'true';

  /// What saving [edits] to [form] writes (6D-R3): only what differs from what
  /// the form showed, as v2 wrote it, since the plugin writes under the same
  /// names itself. A field put back to what it was is no change.
  ///
  /// An address is stored as the website address, whichever field has it. One
  /// that was typed is cut to its origin ([skyStreamWebsiteOf], whose
  /// [FormatException] it throws), and one the plugin lists stays as listed.
  /// For a plugin that makes its list of providers, a save also leaves the
  /// mark that makes the list it has an old one ([kSkyStreamSavedKey]).
  SkyStreamFormSave changesOf(SkyStreamForm form, SkyStreamFormEdits edits) {
    final values = <String, String?>{};
    final byKey = {for (final field in form.fields) field.key: field};
    ({String? url})? address;
    void move(String? url) {
      if (url != this.address) address = (url: url);
    }

    if (edits.address case (:final url)) {
      final listed = form.domains.any((domain) => domain.url == url);
      move(url == null || listed ? url : skyStreamWebsiteOf(url));
    }
    for (final MapEntry(:key, value: edited) in edits.fields.entries) {
      final field = byKey[key];
      if (field == null) {
        // The key is the plugin's own text, so it is not said.
        throw ArgumentError('a changed field is not in the form');
      }
      if (edited == of(form, field)) continue;
      if (field.isAddress) {
        move(
          field.type == SkyStreamSettingType.select
              ? (edited.isEmpty ? null : edited)
              : skyStreamWebsiteOf(edited),
        );
        continue;
      }
      final value = switch (field.type) {
        SkyStreamSettingType.url => skyStreamWebsiteOf(edited) ?? '',
        SkyStreamSettingType.toggle ||
        SkyStreamSettingType.toggleGroup => field.shown(edited),
        SkyStreamSettingType.select || SkyStreamSettingType.text => edited,
      };
      if (value != of(form, field)) values[key] = value;
    }
    for (final MapEntry(key: id, value: on) in edits.providers.entries) {
      if (on != isOn(id)) values['$kSkyStreamProviderSwitch$id'] = '$on';
    }
    if (form.makesProviders && (values.isNotEmpty || address != null)) {
      values[kSkyStreamSavedKey] =
          '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
    }
    return SkyStreamFormSave(
      values: Map.unmodifiable(values),
      address: address,
    );
  }

  static final Random _random = Random();

  @override
  String toString() =>
      'SkyStreamFormValues(${preferences.length} values'
      '${address == null ? '' : ', an address'})';
}

/// [typed], a website address a person typed, as v2 kept one: its origin, with
/// `https://` before a bare host. Null for nothing typed, which means the
/// extension's own. Anything that is no http or https address throws a
/// [FormatException] that doesn't quote it.
String? skyStreamWebsiteOf(String typed) {
  final text = typed.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(
    RegExp('^https?://', caseSensitive: false).hasMatch(text)
        ? text
        : text.contains('://')
        ? ''
        : 'https://$text',
  );
  final host = uri?.host ?? '';
  // A space, say, is percent-encoded in a host, and no name has a percent.
  if (uri == null || host.isEmpty || host.contains('%')) {
    throw const FormatException('not a website address');
  }
  return uri.origin;
}
