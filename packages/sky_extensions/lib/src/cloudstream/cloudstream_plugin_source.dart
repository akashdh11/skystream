/// A CloudStream plugin as the runtime knows it before loading it: read from
/// 2C's store rows (plan 2F-3, Ruling 2F-11). Reading evaluates nothing.
library;

import 'dart:convert';
import 'dart:isolate';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionPluginRecord;

import '../logging/extension_log.dart';
import '../model/same_entries.dart';
import '../runtime/extension_worker.dart';

/// A provider (CloudStream's `MainAPI`) a plugin registered when last loaded:
/// v2's `CsProviderInfo`. It lists a plugin's providers without starting the
/// engine.
@immutable
final class CloudStreamProviderInfo {
  const CloudStreamProviderInfo({
    required this.name,
    this.mainUrl = '',
    this.lang,
    this.types = const [],
    this.hasMainPage = false,
    this.sections = const [],
    this.oneSectionAtATime = false,
  });

  /// Reads one entry of a row's `providers`, as v2's `CsProviderInfo.fromJson`
  /// did.
  factory CloudStreamProviderInfo.fromJson(Map<String, dynamic> json) =>
      CloudStreamProviderInfo(
        name: json['name'] as String,
        mainUrl: json['mainUrl'] as String? ?? '',
        lang: json['lang'] as String?,
        types: [...?(json['types'] as List?)?.whereType<String>()],
        hasMainPage: json['hasMainPage'] as bool? ?? false,
        sections: [...?(json['sections'] as List?)?.whereType<String>()],
        oneSectionAtATime: json['sequentialMainPage'] as bool? ?? false,
      );

  final String name;
  final String mainUrl;
  final String? lang;

  /// CloudStream `TvType` names, such as `Movie`, `TvSeries`, `Anime`, `Live`.
  final List<String> types;
  final bool hasMainPage;

  /// Home page section names, in the provider's order.
  final List<String> sections;

  /// Whether its site bears no more than one request for a home section at a
  /// time: CloudStream's `sequentialMainPage`.
  final bool oneSectionAtATime;

  /// What a row's details keep of it, as v2's `CsProviderInfo.toJson` wrote
  /// it, and [CloudStreamProviderInfo.fromJson] reads (plan 2H-7). What v2
  /// didn't know, [oneSectionAtATime], is written only where it is so.
  Map<String, dynamic> toJson() => {
    'name': name,
    'mainUrl': mainUrl,
    'lang': lang,
    'types': types,
    'hasMainPage': hasMainPage,
    'sections': sections,
    if (oneSectionAtATime) 'sequentialMainPage': true,
  };

  /// Equal in every field, the lists' entries in their order: part of the
  /// one equality the runtime tells a changed source by
  /// ([CloudStreamPluginSource.==], Ruling 2J-35). A field added to this
  /// class joins it, and [hashCode].
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloudStreamProviderInfo &&
          other.name == name &&
          other.mainUrl == mainUrl &&
          other.lang == lang &&
          sameEntries(other.types, types) &&
          other.hasMainPage == hasMainPage &&
          sameEntries(other.sections, sections) &&
          other.oneSectionAtATime == oneSectionAtATime;

  @override
  int get hashCode => Object.hash(
    name,
    mainUrl,
    lang,
    Object.hashAll(types),
    hasMainPage,
    Object.hashAll(sections),
    oneSectionAtATime,
  );
}

/// One installed CloudStream plugin: what the CloudStream runtime registers.
@immutable
final class CloudStreamPluginSource {
  const CloudStreamPluginSource({
    required this.id,
    required this.name,
    required this.version,
    required this.repositoryUrl,
    required this.filePath,
    this.url,
    this.providers = const [],
    this.extractors = 0,
    this.hasSettings,
    this.hadSettings,
  });

  /// Reads [rows], each an installed plugin's record and its `detailsJson`,
  /// decoded off the calling isolate (Review Focus 5). A row with no details,
  /// or details that cannot be read, is left out, with a line to [log] that
  /// names the plugin and quotes nothing of the details.
  ///
  /// `file` resolves as v2's `CsInstalledPlugin.fromJson` resolved it: as it
  /// is when it starts with `/` or holds `:`, else under [cloudStreamRoot];
  /// a row that has only v2's old absolute `filePath` keeps the part inside
  /// `/extensions/cloudstream/`.
  static Future<List<CloudStreamPluginSource>> readAll(
    List<(ExtensionPluginRecord, String?)> rows, {
    required String cloudStreamRoot,
    ExtensionLog? log,
  }) async {
    if (rows.isEmpty) return const [];
    final inputs = [
      for (final (record, details) in rows)
        (
          record.id.id,
          record.name,
          record.installedVersion,
          record.repositoryUrl,
          details,
        ),
    ];
    final decoded = await runExtensionWorker(
      () => _decodeAll(inputs, cloudStreamRoot),
      debugName: _isolateName,
    );
    debugLastDecodedOn = decoded.decodedOn;
    final sources = <CloudStreamPluginSource>[];
    for (var i = 0; i < rows.length; i++) {
      final entry = decoded.entries[i];
      if (entry == null) {
        log?.call(
          'CloudStream plugin ${rows[i].$1.id.label} has no readable details; '
          'skipped',
          warning: true,
        );
        continue;
      }
      sources.add(
        CloudStreamPluginSource(
          id: rows[i].$1.id,
          name: entry.name,
          version: entry.version,
          repositoryUrl: entry.repositoryUrl,
          url: entry.url,
          filePath: entry.filePath,
          providers: entry.providers,
          extractors: entry.extractors,
          hasSettings: entry.hasSettings,
          hadSettings: entry.hadSettings,
        ),
      );
    }
    return sources;
  }

  static const String _isolateName = 'cloudstream-sources';

  /// The name of the isolate the last [readAll] decoded on, for tests.
  @visibleForTesting
  static String? debugLastDecodedOn;

  /// The plugin's id: the repository's slug and the internal name.
  final ExtensionId id;

  final String name;

  /// The installed version, as the row keeps it.
  final String version;

  final String repositoryUrl;

  /// The `.cs3` download's address, when the details have one.
  final String? url;

  /// The `.cs3` file, resolved against the CloudStream folder.
  final String filePath;
  final List<CloudStreamProviderInfo> providers;

  /// The link extractors it registered, which other plugins' links can come
  /// through.
  final int extractors;

  /// Whether it has a settings screen; null until a load says.
  final bool? hasSettings;

  /// Whether the version before this one had a settings screen: what is
  /// believed of this one until a load says ([hasSettings]). Null when nobody
  /// ever knew, and after a fresh install.
  final bool? hadSettings;

  /// This source, with what a load told of the plugin where it is given: its
  /// settings screen ([hasSettings]), its [providers] and its link
  /// [extractors]. Every other field is kept, so a new field is kept here and
  /// its callers change nothing. A new field joins [==] and [hashCode] too.
  CloudStreamPluginSource copyWith({
    bool? hasSettings,
    List<CloudStreamProviderInfo>? providers,
    int? extractors,
  }) => CloudStreamPluginSource(
    id: id,
    name: name,
    version: version,
    repositoryUrl: repositoryUrl,
    filePath: filePath,
    url: url,
    providers: providers ?? this.providers,
    extractors: extractors ?? this.extractors,
    hasSettings: hasSettings ?? this.hasSettings,
    hadSettings: hadSettings,
  );

  /// A plugin that only contributes link extractors.
  bool get extractorOnly => providers.isEmpty && extractors > 0;

  /// A plugin with neither providers nor extractors.
  bool get utility => providers.isEmpty && extractors == 0;

  /// Equal in every field, its [providers] too, in their order: the one
  /// equality `CloudStreamRuntime.register` tells a changed source by, so a
  /// source registered again that differs in any field fires its
  /// `registryChanged` (Ruling 2J-35). A field added to this class joins it,
  /// [hashCode] and [copyWith].
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloudStreamPluginSource &&
          other.id == id &&
          other.name == name &&
          other.version == version &&
          other.repositoryUrl == repositoryUrl &&
          other.url == url &&
          other.filePath == filePath &&
          sameEntries(other.providers, providers) &&
          other.extractors == extractors &&
          other.hasSettings == hasSettings &&
          other.hadSettings == hadSettings;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    version,
    repositoryUrl,
    url,
    filePath,
    Object.hashAll(providers),
    extractors,
    hasSettings,
    hadSettings,
  );

  @override
  String toString() => 'CloudStreamPluginSource(${id.label}, v$version)';
}

typedef _Entry = ({
  String name,
  String version,
  String repositoryUrl,
  String? url,
  String filePath,
  List<CloudStreamProviderInfo> providers,
  int extractors,
  bool? hasSettings,
  bool? hadSettings,
});

typedef _Input = (String, String?, String?, String?, String?);

({List<_Entry?> entries, String? decodedOn}) _decodeAll(
  List<_Input> inputs,
  String root,
) => (
  entries: [for (final input in inputs) _decode(input, root)],
  decodedOn: Isolate.current.debugName,
);

_Entry? _decode(_Input input, String root) {
  final (packageId, recordName, installedVersion, recordRepository, details) =
      input;
  if (details == null) return null;
  try {
    final json = jsonDecode(details);
    if (json is! Map) return null;
    final info = json['info'] is Map
        ? Map<String, dynamic>.from(json['info'] as Map)
        : const <String, dynamic>{};
    final file = _resolve(Map<String, dynamic>.from(json), root);
    if (file == null) return null;
    return (
      name:
          recordName ??
          info['name'] as String? ??
          info['internalName'] as String? ??
          packageId.split('/').last,
      version: installedVersion ?? '${(info['version'] as num?)?.toInt() ?? 0}',
      repositoryUrl: recordRepository ?? json['repositoryUrl'] as String? ?? '',
      url: info['url'] as String?,
      filePath: file,
      providers: [
        for (final p in (json['providers'] as List?) ?? const [])
          if (p is Map)
            CloudStreamProviderInfo.fromJson(Map<String, dynamic>.from(p)),
      ],
      extractors: (json['extractors'] as num?)?.toInt() ?? 0,
      hasSettings: json['hasSettings'] as bool?,
      hadSettings: switch (json['hadSettings']) {
        final bool had => had,
        _ => null,
      },
    );
  } on Object {
    return null;
  }
}

/// v2's `CsInstalledPlugin._resolve`.
String? _resolve(Map<String, dynamic> json, String root) {
  final file = json['file'] as String?;
  if (file != null) {
    return file.startsWith('/') || file.contains(':') ? file : '$root/$file';
  }
  final legacyPath = json['filePath'] as String?;
  if (legacyPath == null) return null;
  final legacy = legacyPath.replaceAll('\\', '/');
  const marker = '/extensions/cloudstream/';
  final at = legacy.indexOf(marker);
  return at < 0 ? legacy : '$root/${legacy.substring(at + marker.length)}';
}
