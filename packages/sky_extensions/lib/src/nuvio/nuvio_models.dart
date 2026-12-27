/// Nuvio's models (plan 2E-3): v2's `nuvio_models.dart`, read tolerantly.
///
/// A Nuvio repository is a manifest that lists JS scrapers:
///
/// ```json
/// { "name": "My plugins", "version": "1.0.0",
///   "scrapers": [ { "id": "x", "name": "X", "version": "1.0.0",
///                   "filename": "x.js", "supportedTypes": ["movie","tv"] } ] }
/// ```
///
/// Each scraper file exports `getStreams(tmdbId, mediaType, season, episode)`,
/// which answers a list of link objects ([NuvioStream]), and may export
/// `onSettings()`, which answers a form ([NuvioSettingsField]).
///
/// **Tolerance** (as 2G's models, Ruling 2G-4): a manifest and a run's answer
/// are only as well-typed as the scraper that wrote them. Every scalar goes
/// through 2G's readers (`stremio_json.dart`): a field of the wrong type is
/// absent, and a number where text is expected is its text. Where v2 read a
/// field with `toString()`, a boolean is its text too, `true` or `false`, as
/// v2 had it (Ruling 2E-19); a map or a list there stays absent. A stream's
/// `infoHash` and its addresses, and a subtitle's `name`, are read only from
/// text. An entry that fails is skipped alone, and nothing throws out of a
/// parse. v2 cast strictly instead, and one wrongly typed field failed the
/// whole manifest, or the whole run.
///
/// **Caps** (Ruling 2E-18): tolerance keeps more of what a scraper sends,
/// never unbounded text. Each text field of a run's answer is cut to its cap
/// as it is read, before anything else reads it, and each list to its count
/// (the constants below). A cut counts UTF-16 code units, as `String.length`
/// does, and never splits a surrogate pair. An address is never cut: one cut
/// short is no address (2G's Ruling 2G-34). So a stream whose address, or
/// whose headers, pass their caps is dropped whole instead, and so is a
/// subtitle whose address does (the final review's M2), each alone, as a bad
/// entry is (Ruling 2E-9). The streams a run keeps are counted by
/// `kNuvioMaxStreams` (`nuvio_results.dart`).
library;

import 'dart:convert' show jsonEncode;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, StreamResult, SubtitleFile;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import '../stremio/stremio_json.dart';
import '../stremio/stremio_ranking.dart' show LinkFacts;
import 'nuvio_facts.dart';

/// The most of a stream's `name`, `title` and `provider` kept. (A Nuvio
/// stream has no description: v2 read none.)
const int kNuvioMaxStreamTextLength = 4096;

/// The most of a stream's `quality`, `language`, `size` and `type` kept.
const int kNuvioMaxStreamFieldLength = 256;

/// The most of each of a subtitle's text fields kept: its label and its
/// language. Its address is kept whole.
const int kNuvioMaxSubtitleFieldLength = 256;

/// The most subtitles a run's answer keeps, across all its streams together.
/// The rest are dropped, silently.
const int kNuvioMaxSubtitles = 500;

/// The longest address a stream may have, in UTF-16 code units: 64 KiB. A
/// stream whose address, its magnet included, is longer is dropped, never
/// cut (the final review's M2).
const int kNuvioMaxStreamUrlLength = 64 * 1024;

/// The most headers a stream may name. A stream with more is dropped.
const int kNuvioMaxStreamHeaders = 64;

/// The longest name or value a stream's header may have, in UTF-16 code
/// units: 8 KiB. A stream with a longer one is dropped.
const int kNuvioMaxStreamHeaderLength = 8 * 1024;

/// The longest address a subtitle may have, in UTF-16 code units: 64 KiB. A
/// subtitle whose address is longer is dropped alone, and takes nothing of
/// the answer's [kNuvioMaxSubtitles].
const int kNuvioMaxSubtitleUrlLength = 64 * 1024;

/// The most of a settings field's `key`, `label`, `description` and
/// `placeholder` kept, and of an option's label.
const int kNuvioMaxSettingsTextLength = 1024;

/// The longest value an option or a default of a settings field may have. A
/// longer one is dropped, never cut: it would be another value.
const int kNuvioMaxSettingsValueLength = 4000;

/// The most characters a settings form may have in all. The page reads every one
/// of them on the UI isolate, so from the field on that goes past it, the rest
/// is dropped.
const int kNuvioMaxSettingsLength = 300 * 1000;

/// The most fields a settings form keeps. The rest are dropped, silently.
const int kNuvioMaxSettingsFields = 200;

/// The most options a settings field keeps. The rest are dropped, silently.
const int kNuvioMaxSettingsOptions = 200;

/// A repository's manifest: its name, its version and the scrapers it lists.
@immutable
final class NuvioManifest {
  const NuvioManifest({
    required this.name,
    required this.version,
    this.description = '',
    this.author,
    this.scrapers = const [],
  });

  final String name;
  final String version;
  final String description;
  final String? author;

  /// The scrapers listed, each with a non-empty id and file name, in the
  /// manifest's order. Two may share an id, as variants for two platforms
  /// do: all are kept, as v2 kept them, and the runtime picks, per id, the
  /// first that this platform supports and that is switched on
  /// (Ruling 2E-23).
  final List<NuvioScraper> scrapers;

  /// Reads [json], the manifest of the repository at [repositoryUrl], or
  /// answers null when [json] is no map. It never throws.
  ///
  /// [repositoryUrl] is the repository's address as its row stores it: each
  /// scraper's id hashes it as it is, and its code resolves against it
  /// normalised ([NuvioScraper]). The manifest the repository serves and v2's
  /// re-encoding of it (a row's listing, facts-v2 §9.2) read alike.
  ///
  /// A scraper is kept only with a non-empty `id` and `filename`; one that is
  /// no map, or that fails, is skipped alone. Entries that share an id are
  /// all kept, in order ([scrapers]). The manifest's own fields are read as
  /// they are, with no default: [isValid] tells a usable one.
  static NuvioManifest? parse(Object? json, {required String repositoryUrl}) {
    try {
      final map = asMap(json);
      if (map == null) return null;
      final scrapers = <NuvioScraper>[];
      for (final entry in asList(map['scrapers']) ?? const <Object?>[]) {
        try {
          final scraper = asMap(entry);
          if (scraper == null) continue;
          final read = NuvioScraper._read(scraper, repositoryUrl);
          if (read != null) scrapers.add(read);
        } on Object {
          // One junk entry must not sink the manifest.
        }
      }
      return NuvioManifest(
        name: asString(map['name']) ?? '',
        version: asString(map['version']) ?? '',
        description: asString(map['description']) ?? '',
        author: asString(map['author']),
        scrapers: scrapers,
      );
    } on Object {
      return null;
    }
  }

  /// v2's rule: a name, a version and at least one scraper.
  bool get isValid =>
      name.trim().isNotEmpty &&
      version.trim().isNotEmpty &&
      scrapers.isNotEmpty;
}

/// One scraper of one repository: v2's `NuvioScraperInfo`, with its id and
/// its code's address.
@immutable
final class NuvioScraper {
  /// The scraper [scraperId] of the repository at [repositoryUrl], the
  /// address as its row stores it.
  ///
  /// - [id] is `ExtensionIds.nuvio(repositoryUrl, scraperId)`, which hashes
  ///   the address as it is given, as v2 hashed the address it had stored
  ///   (2C's ids, and v2's code files, depend on it);
  /// - [manifestUrl] is the address normalised (v2's
  ///   `normalizeManifestUrl`);
  /// - [codeUrl] is [filename] resolved against [manifestUrl].
  NuvioScraper({
    required String repositoryUrl,
    required this.scraperId,
    required this.name,
    required this.version,
    required this.filename,
    this.description = '',
    this.author = '',
    this.supportedTypes = const ['movie', 'tv'],
    this.manifestEnabled = true,
    this.logo,
    this.contentLanguage = const [],
    this.hasSettings = false,
    this.formats = const [],
    this.limited = false,
    this.supportedPlatforms = const [],
    this.disabledPlatforms = const [],
  }) : id = ExtensionIds.nuvio(repositoryUrl, scraperId),
       manifestUrl = ExtensionIds.normalizeNuvioAddress(repositoryUrl),
       codeUrl = _codeUrlOf(
         ExtensionIds.normalizeNuvioAddress(repositoryUrl),
         filename,
       );

  /// `<repository slug>/<scraperId>`: what a failure, a log line, a choice
  /// row and a status name the scraper by.
  final ExtensionId id;

  /// The repository's manifest address, normalised.
  final String manifestUrl;

  /// The scraper's id within its manifest: v2's `NuvioScraperInfo.id`. Another
  /// repository can list the same one: what is kept for a scraper goes by [id].
  final String scraperId;

  final String name;
  final String description;

  /// The version, trimmed, or `0.0.0` when the manifest gives none.
  final String version;

  /// The code file: a bare name, a path relative to the manifest, or an
  /// absolute address.
  final String filename;

  final String author;

  /// `movie`, `tv` and their aliases; `movie` and `tv` when the manifest
  /// lists none.
  final List<String> supportedTypes;

  /// The manifest's own switch (`enabled`), true unless it says false. A
  /// choice row of the person's overrides it (Ruling 2E-10).
  final bool manifestEnabled;

  final String? logo;
  final List<String> contentLanguage;

  /// The scraper exposes `onSettings()`, and expects its form's values back.
  final bool hasSettings;

  /// The containers the scraper produces (`mp4`, `mkv`, `m3u8`, `torrent`):
  /// `formats`, else `supportedFormats`.
  final List<String> formats;

  /// The manifest's hint that the scraper answers few links.
  final bool limited;

  /// Platform gating, as Nuvio's `isSupportedOnCurrentPlatform`.
  final List<String> supportedPlatforms;
  final List<String> disabledPlatforms;

  /// v2's `resolveCodeUrl`: [filename] resolved against [manifestUrl], each
  /// of its path segments encoded first, so a space, `#` or `?` in a name
  /// stays in the path. An absolute file name (one with `://`) is used as it
  /// is.
  ///
  /// When the file name is blank, or does not resolve, it is the empty
  /// address, `Uri()`: v2 had none there, and refused the scraper when its
  /// code was asked for, as the code store does.
  final Uri codeUrl;

  /// Whether the scraper answers [type], read as v2's `normalizeType` reads
  /// both sides ([normalizeNuvioType]).
  bool supportsType(String type) {
    final wanted = normalizeNuvioType(type);
    return supportedTypes.any((t) => normalizeNuvioType(t) == wanted);
  }

  /// Nuvio's rule: [disabledPlatforms] always wins, and an empty
  /// [supportedPlatforms] means everywhere. Case is ignored.
  bool isSupportedOn(String platform) {
    final p = platform.toLowerCase();
    if (disabledPlatforms.any((e) => e.toLowerCase() == p)) return false;
    if (supportedPlatforms.isEmpty) return true;
    return supportedPlatforms.any((e) => e.toLowerCase() == p);
  }

  @override
  String toString() => 'NuvioScraper(${id.label}, v$version)';

  /// Reads the scraper [json] describes, or null when it has no `id` or no
  /// `filename` (v2's `NuvioScraperInfo.fromJson`, read tolerantly), or an `id`
  /// longer than one can be ([ExtensionIds.longestNuvioScraperId]).
  static NuvioScraper? _read(Map<String, Object?> json, String repositoryUrl) {
    final scraperId = asString(json['id']) ?? '';
    final filename = asString(json['filename']) ?? '';
    if (scraperId.isEmpty || filename.isEmpty) return null;
    if (scraperId.length > ExtensionIds.longestNuvioScraperId) return null;
    final version = asString(json['version'])?.trim() ?? '';
    final types = asStringList(json['supportedTypes']);
    final formats = asStringList(json['formats']);
    return NuvioScraper(
      repositoryUrl: repositoryUrl,
      scraperId: scraperId,
      name: asString(json['name']) ?? '',
      version: version.isEmpty ? '0.0.0' : version,
      filename: filename,
      description: asString(json['description']) ?? '',
      author: asString(json['author']) ?? '',
      supportedTypes: types.isEmpty ? const ['movie', 'tv'] : types,
      manifestEnabled: asBool(json['enabled']) ?? true,
      logo: asString(json['logo']),
      contentLanguage: asStringList(json['contentLanguage']),
      hasSettings: asBool(json['hasSettings']) ?? false,
      formats: formats.isEmpty
          ? asStringList(json['supportedFormats'])
          : formats,
      limited: asBool(json['limited']) ?? false,
      supportedPlatforms: asStringList(json['supportedPlatforms']),
      disabledPlatforms: asStringList(json['disabledPlatforms']),
    );
  }

  /// [filename] resolved against [manifestUrl] ([codeUrl]). It never
  /// throws: what does not resolve is `Uri()`.
  static Uri _codeUrlOf(String manifestUrl, String filename) {
    if (filename.trim().isEmpty) return Uri();
    final manifest = Uri.tryParse(manifestUrl);
    if (manifest == null) return Uri();
    try {
      // A manifest may list a file whose name carries a space, `#` or `?`:
      // a bare resolve would start a fragment at the `#` and a query at the
      // `?`, and the fetch would 404. An absolute file name is a full
      // address on its own; encoding it would break its scheme.
      if (filename.contains('://')) return manifest.resolve(filename);
      final encoded = filename.split('/').map(Uri.encodeComponent).join('/');
      return manifest.resolve(encoded);
    } on FormatException {
      // A malformed absolute address. (A lone surrogate does not throw:
      // `encodeComponent` writes it as U+FFFD.)
      return Uri();
    }
  }
}

/// [type] as Nuvio says it, v2's `normalizeType`: `series`, `show` and
/// `anime` are `tv`, `film` is `movie`, and case is ignored. Nuvio says
/// `movie` and `tv`; SkyStream and Stremio say `movie` and `series`.
String normalizeNuvioType(String type) {
  final t = type.toLowerCase();
  if (t == 'series' || t == 'show' || t == 'anime') return 'tv';
  if (t == 'film') return 'movie';
  return t;
}

/// v2's sortable version compare, by which an update is told: `1.0.10` is
/// after `1.0.9`.
///
/// A leading `v` is dropped, and each side splits on `.`, `-` and `+`. Parts
/// that are both numbers compare as numbers, any other pair as text, and a
/// missing part is `0`.
int compareNuvioVersions(String a, String b) {
  final left = _versionParts(a);
  final right = _versionParts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : '0';
    final r = i < right.length ? right[i] : '0';
    final li = int.tryParse(l);
    final ri = int.tryParse(r);
    if (li != null && ri != null) {
      if (li != ri) return li.compareTo(ri);
    } else {
      final byText = l.compareTo(r);
      if (byText != 0) return byText;
    }
  }
  return 0;
}

List<String> _versionParts(String version) =>
    version.trim().replaceAll(_leadingV, '').split(_versionSeparators);

final RegExp _leadingV = RegExp('^v');
final RegExp _versionSeparators = RegExp(r'[.\-+]');

/// One field of a scraper's `onSettings()` form.
///
/// Nuvio renders `header`, `info`, `text`, `select`, `toggle` and `number`;
/// the values are kept per scraper and handed back to it as its
/// `SCRAPER_SETTINGS`.
@immutable
final class NuvioSettingsField {
  const NuvioSettingsField({
    required this.type,
    this.key = '',
    this.label = '',
    this.description,
    this.placeholder,
    this.isPassword = false,
    this.defaultValue,
    this.options = const [],
  });

  /// One of [_types], in lower case.
  final String type;

  /// `key`, else `name`, as some plugins name it: at most
  /// [kNuvioMaxSettingsTextLength] characters.
  final String key;

  /// At most [kNuvioMaxSettingsTextLength] characters.
  final String label;

  /// At most [kNuvioMaxSettingsTextLength] characters.
  final String? description;

  /// At most [kNuvioMaxSettingsTextLength] characters.
  final String? placeholder;
  final bool isPassword;

  /// `defaultValue`, else `default`, as every provider in All-in-One-Nuvio
  /// writes it: any JSON value, as the scraper gave it, or null for one that is
  /// longer than [kNuvioMaxSettingsValueLength].
  final Object? defaultValue;

  /// A select's options, at most [kNuvioMaxSettingsOptions]: `{label, value}`
  /// objects with a non-empty value, or plain values, each its own label. One
  /// whose value is longer than [kNuvioMaxSettingsValueLength] is dropped.
  final List<({String label, String value})> options;

  /// Reads a form: each entry that is a field of a known type, in order, the
  /// first [kNuvioMaxSettingsFields] kept, and no more than
  /// [kNuvioMaxSettingsLength] characters of them. A field with no type is `info`;
  /// one of an unknown type, or that is no map, or that fails, is dropped
  /// alone. Anything but a list is no form. It never throws.
  static List<NuvioSettingsField> parseLayout(Object? json) {
    final list = asList(json);
    if (list == null) return const [];
    final out = <NuvioSettingsField>[];
    var length = 0;
    for (final entry in list) {
      if (out.length >= kNuvioMaxSettingsFields) break;
      try {
        final map = asMap(entry);
        if (map == null) continue;
        final field = _read(map);
        if (field == null) continue;
        length += field._length;
        if (length > kNuvioMaxSettingsLength) break;
        out.add(field);
      } on Object {
        // One junk field must not sink the form.
      }
    }
    return out;
  }

  /// The values a scraper sees before the person changes anything: each
  /// keyed field's default, when it has one.
  static Map<String, Object?> defaults(List<NuvioSettingsField> layout) => {
    for (final field in layout)
      if (field.key.isNotEmpty && field.defaultValue != null)
        field.key: field.defaultValue,
  };

  static const _types = {
    'header',
    'info',
    'text',
    'select',
    'toggle',
    'number',
  };

  /// v2's `NuvioSettingsField.fromJson`, read tolerantly. v2 read the key,
  /// the label, the description, the placeholder and each option's value and
  /// label with `toString()`, so a boolean there is its text; it cast the
  /// type, and kept only plain options that were text.
  static NuvioSettingsField? _read(Map<String, Object?> json) {
    final type = asString(json['type'])?.toLowerCase() ?? 'info';
    if (!_types.contains(type)) return null;
    final options = <({String label, String value})>[];
    for (final entry in asList(json['options']) ?? const <Object?>[]) {
      if (options.length >= kNuvioMaxSettingsOptions) break;
      final map = asMap(entry);
      if (map != null) {
        final value = _text(map['value']) ?? '';
        if (value.isEmpty || value.length > kNuvioMaxSettingsValueLength) {
          continue;
        }
        final label = _settingsText(map['label']) ?? _settingsText(value)!;
        options.add((label: label, value: value));
      } else if (asString(entry) case final value?
          when value.length <= kNuvioMaxSettingsValueLength) {
        options.add((label: _settingsText(value)!, value: value));
      }
    }
    return NuvioSettingsField(
      type: type,
      key: _settingsText(json['key']) ?? _settingsText(json['name']) ?? '',
      label: _settingsText(json['label']) ?? '',
      description: _settingsText(json['description']),
      placeholder: _settingsText(json['placeholder']),
      isPassword: asBool(json['isPassword']) ?? false,
      defaultValue: switch (json['defaultValue'] ?? json['default']) {
        final value when _valueLength(value) > kNuvioMaxSettingsValueLength =>
          null,
        final value => value,
      },
      options: options,
    );
  }

  static String? _settingsText(Object? value) =>
      _text(value, max: kNuvioMaxSettingsTextLength);

  static int _valueLength(Object? value) => switch (value) {
    null || bool() || num() => 0,
    final String text => text.length,
    _ => jsonEncode(value).length,
  };

  /// How many characters of it a page has to read.
  int get _length => options.fold(
    key.length +
        label.length +
        (description?.length ?? 0) +
        (placeholder?.length ?? 0) +
        _valueLength(defaultValue),
    (sum, option) => sum + option.label.length + option.value.length,
  );
}

/// One link a scraper's run produced: v2's `NuvioStreamResult`.
///
/// The run's parser reads it in the pool's worker ([NuvioStream.fromJson]),
/// which knows no more of the scraper than its name; the runtime then stamps
/// it with its scraper ([foundBy]), as v2 read it with the scraper's id and
/// name.
@immutable
final class NuvioStream {
  /// Makes a stream and works out, once, what its texts and its address say
  /// ([facts], [ownText], [qualityWords] and [playerTitle]). So every way of
  /// making one has them, the parser's and a test's, and no pattern runs over
  /// its text when it is ranked, shown or played.
  ///
  /// [writtenBy] is what its scraper is called, made once for a whole run.
  /// Without it, it is made of [scraperName].
  NuvioStream({
    required this.url,
    this.title,
    this.name,
    this.quality,
    this.size,
    this.language,
    this.provider,
    this.type,
    this.seeders,
    this.infoHash,
    this.headers,
    this.subtitles = const [],
    this.scraper,
    this.scraperName = '',
    NuvioScraperName? writtenBy,
  }) : _derived = deriveNuvioStream(
         writtenBy: writtenBy ?? NuvioScraperName(scraperName),
         url: url,
         isDirect: !url.startsWith('magnet:') && (infoHash ?? '').isEmpty,
         quality: quality,
         name: name,
         title: title,
         size: size,
         seeders: seeders,
       );

  /// [stream], stamped with [scraper]: what was read of it is kept.
  NuvioStream._foundBy(NuvioStream stream, NuvioScraper scraper)
    : url = stream.url,
      title = stream.title,
      name = stream.name,
      quality = stream.quality,
      size = stream.size,
      language = stream.language,
      provider = stream.provider,
      type = stream.type,
      seeders = stream.seeders,
      infoHash = stream.infoHash,
      headers = stream.headers,
      subtitles = stream.subtitles,
      scraper = scraper.id,
      scraperName = _clean(scraper.name),
      _derived = stream._derived;

  /// What to play: the entry's address, or a magnet made of its `infoHash`.
  final String url;

  /// The entry's `title`, else its `name`, cleaned of zero-width padding; null
  /// with neither. Its scraper's name is never put here, as v2 did: it says
  /// nothing of the link ([foundBy]).
  final String? title;

  /// The entry's `name`, cleaned of zero-width padding.
  final String? name;

  /// The entry's `quality`, its scraper's own word for it; null with none. The
  /// height its texts or its address name is in [facts].
  final String? quality;

  /// `size`, else `sizeBytes`, `filesize` or `bytes`, as `2.0 GB`.
  final String? size;

  final String? language;
  final String? provider;
  final String? type;

  /// `seeders`: a number, or text that reads as one. Below 0, as a scraper may
  /// say that nobody counted, it is none.
  final int? seeders;

  final String? infoHash;

  /// The headers its address needs: `headers`, else
  /// `behaviorHints.proxyHeaders.request`, else `behaviorHints.headers`,
  /// else `requestHeaders`. Null when none.
  final Map<String, String>? headers;

  final List<SubtitleFile> subtitles;

  /// The scraper that found it, once stamped ([foundBy]); null before.
  final ExtensionId? scraper;

  /// That scraper's name, cleaned of zero-width padding, once stamped; empty
  /// before, and for one whose name is blank.
  final String scraperName;

  final NuvioDerived _derived;

  /// What its texts and its address say of it, but for its scraper's name in
  /// them: what ranks it, what its row shows, and the height the player is told
  /// ([toStreamResult]).
  LinkFacts get facts => _derived.facts;

  /// What its scraper wrote about it, on one line: its [name], then its
  /// [title], and only one of them when it says the other too. Empty with
  /// neither.
  String get ownText => _derived.ownText;

  /// The words of its [quality] that neither [ownText] nor a badge says, when
  /// they name a camera copy or nobody knows its height: "CAM", "WEB-DL". Else
  /// empty. A "CAM Movies" in its text, its scraper's name, says no "CAM".
  String get qualityWords => _derived.qualityWords;

  /// Its [title] as the player may show it ([label]): without a name of its
  /// scraper that reads as a height, as "UHD Flicks" does, and empty when it
  /// says no more than that name; else as it was sent.
  String? get playerTitle => _derived.playerTitle;

  /// Reads one entry of a run's `streams`: v2's `NuvioStreamResult.fromJson`
  /// rules (facts-v2 §6.4), read tolerantly and capped. Null for an entry
  /// with nothing to play: no address and no `infoHash`; and for one past a
  /// cap no text cut may meet: an address over [kNuvioMaxStreamUrlLength],
  /// more headers than [kNuvioMaxStreamHeaders], or a header's name or value
  /// over [kNuvioMaxStreamHeaderLength] (the final review's M2).
  ///
  /// - **The address** is the first of `url`, `link`, `stream`, `file` and
  ///   `externalUrl` that is non-blank text, or an object with a non-blank
  ///   text `url`. Such an object is the embedded stream: its fields win, and
  ///   the entry gives only what it lacks. Else `behaviorHints.directUrl`, or
  ///   `behaviorHints.url`. Only text is an address, and it is never cut.
  /// - **`infoHash`** is read only from text, the embedded stream's first;
  ///   a number is dropped, as is a subtitle's `name` that is no text.
  /// - **The text** v2 read with `toString()` reads a boolean as its text.
  ///   The name, title and provider are cut to [kNuvioMaxStreamTextLength];
  ///   the quality, language, size and type to [kNuvioMaxStreamFieldLength];
  ///   a subtitle's label and language to [kNuvioMaxSubtitleFieldLength].
  /// - **Subtitles:** at most [maxSubtitles], the rest of the answer's
  ///   budget ([kNuvioMaxSubtitles]); one whose address is over
  ///   [kNuvioMaxSubtitleUrlLength] is dropped alone, and counts none.
  /// - Every other field is read as [title], [quality] and the rest say.
  ///
  /// [writtenBy], what the run's scraper is called, is left out where the
  /// texts are read for what they say of the link, and stays in them.
  static NuvioStream? fromJson(
    Map<String, Object?> json, {
    int maxSubtitles = kNuvioMaxSubtitles,
    NuvioScraperName? writtenBy,
  }) {
    String? url;
    Map<String, Object?>? embedded;
    for (final key in _addressKeys) {
      final candidate = json[key];
      if (candidate is String) {
        final text = candidate.trim();
        if (text.isEmpty) continue;
        url = text;
        break;
      }
      final map = asMap(candidate);
      if (map == null) continue;
      final nested = asTextOnly(map['url'])?.trim() ?? '';
      if (nested.isEmpty) continue;
      url = nested;
      embedded = map;
      break;
    }
    final source = embedded ?? json;

    /// [key] read by [read] from the embedded stream, else from the entry.
    T? pick<T>(String key, T? Function(Object? value) read) =>
        read(source[key]) ?? (embedded == null ? null : read(json[key]));

    final hints =
        asMap(source['behaviorHints']) ??
        asMap(json['behaviorHints']) ??
        const <String, Object?>{};
    if (url == null) {
      final direct = asTextOnly(hints['directUrl']) ?? asTextOnly(hints['url']);
      if (direct != null && direct.trim().isNotEmpty) url = direct.trim();
    }

    final infoHash = pick('infoHash', asTextOnly)?.trim();
    if (url == null && (infoHash == null || infoHash.isEmpty)) return null;
    final address = url ?? _magnetOf(infoHash, pick('fileIdx', asInt));
    if (address.length > kNuvioMaxStreamUrlLength) return null;

    final headers =
        _headersOf(pick('headers', asMap)) ??
        _headersOf(asMap(hints['proxyHeaders'])?['request']) ??
        _headersOf(hints['headers']) ??
        _headersOf(pick('requestHeaders', asMap));
    if (headers != null && _overCaps(headers)) return null;

    final subtitles = <SubtitleFile>[];
    for (final entry in pick('subtitles', asList) ?? const <Object?>[]) {
      if (subtitles.length >= maxSubtitles) break;
      final map = asMap(entry);
      if (map == null) continue;
      final address = asTextOnly(map['url']);
      if (address == null || address.isEmpty) continue;
      if (address.length > kNuvioMaxSubtitleUrlLength) continue;
      final lang =
          _subtitleText(map['language']) ?? _subtitleText(map['lang']) ?? 'und';
      final label = asTextOnly(map['name']);
      subtitles.add(
        SubtitleFile(
          url: address,
          label: label == null
              ? lang
              : cutText(label, kNuvioMaxSubtitleFieldLength),
          lang: lang,
        ),
      );
    }

    final rawTitle = pick('title', _longText) ?? pick('name', _longText);
    final title = rawTitle == null ? null : _clean(rawTitle);
    final rawName = pick('name', _longText);
    final name = rawName == null ? null : _clean(rawName);
    return NuvioStream(
      url: address,
      title: title,
      name: name,
      quality: _cleanOrNull(pick('quality', _shortText)),
      size:
          _cleanOrNull(pick('size', _shortText)) ??
          _sizeOf(
            pick('sizeBytes', _number) ??
                pick('filesize', _number) ??
                pick('bytes', _number),
          ),
      language: _cleanOrNull(pick('language', _shortText)),
      provider: _cleanOrNull(pick('provider', _longText)),
      type: pick('type', _shortText),
      seeders: pick('seeders', _count),
      infoHash: infoHash,
      headers: headers,
      subtitles: subtitles,
      writtenBy: writtenBy,
    );
  }

  /// This stream, stamped with [scraper], which found it: its id and its
  /// name.
  ///
  /// That changes nothing the stream says ([facts]). A stream whose entry had
  /// neither a title nor a name stays without one: v2 made its scraper's name
  /// its title, and read it as one, so every bare link of a "4K Hub" ranked as
  /// 4K, and one of "TS Movies" as a camera copy.
  NuvioStream foundBy(NuvioScraper scraper) =>
      NuvioStream._foundBy(this, scraper);

  bool get isTorrent => !facts.isDirect;

  /// The label the player shows beside its provider: its scraper's own quality,
  /// else the height it is known to have, then its size, language and seeds.
  ///
  /// When its scraper sent none of these, its [playerTitle] tells it from the
  /// next link, behind that height ("1080p · Server 2 Hindi") unless the title
  /// says a height itself. Without a title the height stands alone, else `Auto`.
  /// The title is cut to [kNuvioMaxStreamFieldLength], as the other parts are:
  /// the player's readers of a label take the square of a run of digits.
  ///
  /// Its scraper's name never stands for it: the player reads a height out of
  /// the label when it is told none, and would take a bare link of a "4K Hub"
  /// for 4K.
  String get label {
    final own = quality?.trim() ?? '';
    final sent = <String>[
      if (own.isNotEmpty) own,
      if (size case final s? when s.trim().isNotEmpty) s.trim(),
      if (language case final l? when l.trim().isNotEmpty) l.trim(),
      if (seeders case final n?) '$n seeds',
    ];
    final title = playerTitle ?? '';
    final isName = title.toLowerCase() == scraperName.toLowerCase();
    final byTitle = sent.isEmpty && title.isNotEmpty && !isName;
    final height = own.isNotEmpty || byTitle && _derived.titleHasHeight
        ? null
        : facts.height;
    final parts = [
      if (height != null) '${height}p',
      ...sent,
      if (byTitle) cutText(title, kNuvioMaxStreamFieldLength),
    ];
    return parts.isEmpty ? 'Auto' : parts.join(' · ');
  }

  /// What the player gets (v2's `toStreamResult`): the address, the label as
  /// its source, the height it is known to have, the scraper and its name,
  /// with the provider after it when there is one, the headers, and the
  /// subtitles, or null for none.
  StreamResult toStreamResult() => StreamResult(
    url: url,
    source: label,
    quality: facts.height,
    providerName: [
      scraperName,
      provider?.trim() ?? '',
    ].where((name) => name.isNotEmpty).join(' · '),
    finder: scraper,
    headers: headers,
    subtitles: subtitles.isEmpty ? null : subtitles,
  );

  static const _addressKeys = ['url', 'link', 'stream', 'file', 'externalUrl'];

  /// [raw]'s entries whose value v2 read as text ([_text]), or null when it
  /// is no map or none does.
  static Map<String, String>? _headersOf(Object? raw) {
    final map = asMap(raw);
    if (map == null) return null;
    final out = <String, String>{};
    for (final MapEntry(:key, :value) in map.entries) {
      final text = _text(value);
      if (text != null) out[key] = text;
    }
    return out.isEmpty ? null : out;
  }

  /// Whether [headers] pass a cap no cut may meet: more than
  /// [kNuvioMaxStreamHeaders] of them, or a name or a value over
  /// [kNuvioMaxStreamHeaderLength].
  static bool _overCaps(Map<String, String> headers) =>
      headers.length > kNuvioMaxStreamHeaders ||
      headers.entries.any(
        (header) =>
            header.key.length > kNuvioMaxStreamHeaderLength ||
            header.value.length > kNuvioMaxStreamHeaderLength,
      );

  /// [value] as a count: a number, or text that reads as one, of 0 or more.
  static int? _count(Object? value) {
    final count = asInt(value);
    return count == null || count < 0 ? null : count;
  }

  /// [value] as a number of bytes: a number, or text that parses as one.
  static double? _number(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static String? _longText(Object? value) =>
      _text(value, max: kNuvioMaxStreamTextLength);

  static String? _shortText(Object? value) =>
      _text(value, max: kNuvioMaxStreamFieldLength);

  static String? _subtitleText(Object? value) =>
      _text(value, max: kNuvioMaxSubtitleFieldLength);
}

/// [value] as text where v2 read it with `toString()` (Ruling 2E-19): a
/// string as it is, a number or a boolean as its text, anything else absent.
/// With [max], cut to it on a boundary that splits no surrogate pair
/// ([cutText]).
String? _text(Object? value, {int? max}) =>
    value is bool ? '$value' : asString(value, max: max);

/// [value] without the zero-width characters providers pad titles and names
/// with (4KHDPod encodes a sort key that way), trimmed: they must not reach
/// the person. A character class: linear in the text.
String _clean(String value) => value.replaceAll(nuvioPadding, '').trim();

String? _cleanOrNull(String? value) {
  if (value == null) return null;
  final cleaned = _clean(value);
  return cleaned.isEmpty ? null : cleaned;
}

/// [bytes] as `2.0 GB`, or null for none, zero, or no finite number.
String? _sizeOf(double? bytes) {
  if (bytes == null || !bytes.isFinite || bytes <= 0) return null;
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 || unit == 0 ? 0 : 1)} '
      '${units[unit]}';
}

/// A scraper's torrent as a magnet, with the file it named as BEP 53's
/// select-only, so a season pack plays that episode.
String _magnetOf(String? infoHash, int? fileIdx) =>
    'magnet:?xt=urn:btih:$infoHash${fileIdx == null ? '' : '&so=$fileIdx'}';
