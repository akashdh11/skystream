/// What a SkyStream call's value becomes (plan 2D-12): v2's unwrapping and
/// v2's parsing (facts §3.6), as top-level parsers the pool's worker applies
/// to each call's value before it answers (Rulings 2D-13 and 2D-42), with the
/// caps applied there. The entities are `sky_core`'s and v2's models
/// (`skystream_models.dart`).
///
/// **v2's unwrapping**, in every parser (`js_engine.dart:879-908`):
/// - the void sentinel arrives as null (the worker maps it);
/// - a string is decoded as JSON, and kept as it is when it is none;
/// - a map is an envelope: `success: true` gives its `data`, and anything else
///   is the plugin's error ([SkyStreamPluginError]), with v2's defaults. A
///   map without `success` is an error too, as it was in v2;
/// - anything else is the value.
///
/// **What a parser does with a malformed result** is what v2's parse did:
/// - **it fails** (it throws, which the pool answers as [ExtensionFailed],
///   naming the export and the error's type) for an item, stream or subtitle
///   that is not an object or whose fields have the wrong type, and for home
///   data or details that are not an object. v2's parse threw there too;
/// - **it skips** what v2 skipped: a home section that is not a list, a
///   sub-provider or setting that is not an object, a sub-provider with no id
///   and a setting with no key;
/// - **it gives nothing** where v2 gave nothing: a search, stream, provider
///   or settings answer that is not a list.
///
/// v2 then turned most failures of `search`, `load`, `loadStreams`,
/// `getProviders` and `getSettings` into an empty answer or a placeholder
/// item, at the call. The provider does not: every failure is typed
/// (`SkyStreamProvider`).
library;

import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaItem, SubtitleFile, parseStreamQuality, sectionNameOf;

import 'skystream_models.dart';
import 'special_addresses.dart';

/// The most items a list answer keeps, and a home section (v2's
/// `_kMaxResultListLength`).
const int kSkyStreamMaxItems = 5000;

/// The most streams a `loadStreams` answer keeps (v2's `_kMaxStreamsPerCall`).
const int kSkyStreamMaxStreams = 200;

/// The most sections Home's feed keeps of a plugin's home (Ruling 3D-10).
const int kHomeFeedMaxSections = 24;

/// The most items Home's feed keeps of a home section (Ruling 3D-10).
const int kHomeFeedMaxItems = 40;

/// The most UTF-16 units of a title's text Home's feed keeps (Ruling
/// 3D-42(c)), so a plugin's titles of a megabyte don't stay in memory for the
/// session.
const int kHomeFeedMaxTitleUnits = 512;

/// The most items a home section's own grid, a View all, keeps of it (plan
/// 3E, Ruling 3E-17): what one section can bring across from the worker
/// ([parseSkyStreamHomeSection]).
const int kHomeSectionMaxItems = 1000;

/// [title] as Home's feed keeps it (Ruling 3D-42(c)): whole when it holds at
/// most [kHomeFeedMaxTitleUnits] UTF-16 units, else cut to that many, one
/// fewer when the last kept would be the first half of a surrogate pair, so
/// a pair is never split. Only a title's text is cut: an address or a
/// section's name never is.
String homeFeedTitleOf(String title) {
  if (title.length <= kHomeFeedMaxTitleUnits) return title;
  final high =
      (title.codeUnitAt(kHomeFeedMaxTitleUnits - 1) & 0xFC00) == 0xD800;
  return title.substring(
    0,
    high ? kHomeFeedMaxTitleUnits - 1 : kHomeFeedMaxTitleUnits,
  );
}

/// How many parses ran in this isolate, for tests: a test that sees no count
/// here after a call knows the parse ran in the worker (Review Focus 5).
@visibleForTesting
int debugSkyStreamParses = 0;

/// A call's answer that is the plugin's error envelope, `{success: false,
/// errorCode, message}`: v2's `JsPluginException`, which the provider throws
/// as `ExtensionFailed` with [message].
@immutable
final class SkyStreamPluginError {
  const SkyStreamPluginError(this.code, this.message);

  /// The envelope's `errorCode`, or v2's `UNKNOWN_ERROR`.
  final String code;

  /// The envelope's `message`, or v2's default: the plugin's own words.
  final String message;

  @override
  String toString() => 'SkyStreamPluginError';
}

/// What `load` answered: the item, and whether it named no address of its
/// own. v2 gave such an item the address it was asked for, which the worker
/// does not know, so the provider gives it. [item]'s address is a placeholder
/// while [needsUrl] holds.
@immutable
final class SkyStreamLoaded {
  const SkyStreamLoaded(this.item, {required this.needsUrl});

  final MultimediaItem item;
  final bool needsUrl;
}

/// A stream as `loadStreams` answered it: v2's fields
/// (`js_based_provider.dart:779-792`), and its addresses still to resolve on
/// the main isolate, where the local proxy is.
@immutable
final class SkyStreamPendingStream {
  const SkyStreamPendingStream({
    required this.address,
    required this.source,
    this.quality,
    this.headers,
    this.subtitles,
    this.drmKid,
    this.drmKey,
    this.licenseUrl,
  });

  final SkyStreamAddress address;
  final String source;
  final int? quality;
  final Map<String, String>? headers;
  final List<SkyStreamPendingSubtitle>? subtitles;
  final String? drmKid;
  final String? drmKey;
  final String? licenseUrl;
}

/// A stream's subtitle, and its address still to resolve, as the stream's is.
@immutable
final class SkyStreamPendingSubtitle {
  const SkyStreamPendingSubtitle(this.file, this.address);

  final SubtitleFile file;
  final SkyStreamAddress address;
}

// -- The parsers (Ruling 2D-42): top-level, for the worker --------------------

/// `getHome`'s answer: each section that is a list, as items, capped. Home
/// data that is no object fails.
Object? parseSkyStreamHome(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! Map) throw const FormatException('home data is no object');
  return <String, List<MultimediaItem>>{
    for (final MapEntry(:key, value: section) in data.entries)
      if (section is List) '$key': _items(section),
  };
}

/// `getHome`'s answer cut for Home's feed (Ruling 3D-10):
/// [parseSkyStreamHome]'s parse, keeping, in the plugin's order, the first
/// [kHomeFeedMaxSections] list sections that hold an item with an address,
/// and of each the first [kHomeFeedMaxItems] items with one. An empty list,
/// and an item whose address is blank, are skipped before they count, so
/// neither takes a place among them, nor crosses to the main isolate (M6).
/// Each kept item's title is cut to [kHomeFeedMaxTitleUnits] UTF-16 units
/// ([homeFeedTitleOf]; Ruling 3D-42(c)), here in the worker; its addresses
/// and the section's name stay as the plugin sent them.
///
/// What it reads fails as [parseSkyStreamHome] fails: home data that is no
/// object, an item that is no object. It reads no section past the cut, and
/// no item past the cut of its section.
Object? parseSkyStreamHomeFeed(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! Map) throw const FormatException('home data is no object');
  final home = <String, List<MultimediaItem>>{};
  for (final MapEntry(:key, value: section) in data.entries) {
    if (home.length == kHomeFeedMaxSections) break;
    if (section is! List) continue;
    final items = _addressedItems(section, most: kHomeFeedMaxItems);
    if (items.isNotEmpty) home['$key'] = items;
  }
  return home;
}

/// `getHome`'s answer read for the one section [key] names, for its own grid
/// (a View all; plan 3E, Ruling 3E-17): a keyed parse, so only that section
/// crosses to the main isolate, where [parseSkyStreamHome]'s brought them
/// all.
///
/// - **The section:** the first list section, in the plugin's order, whose
///   name with every leading U+FEFF taken off equals [key]'s likewise, by
///   sky_core's [sectionNameOf], the one rule Home's View all and Home's
///   sources share (Ruling 3E-47(b)). A location drops a leading U+FEFF, so
///   a View all restored from one asks for its section without the mark its
///   name may have (Ruling 3E-16, M6). Null when no list section has that
///   name.
/// - **Its items:** the first [kHomeSectionMaxItems] with an address, among
///   the first [kSkyStreamMaxItems] that [parseSkyStreamHome] would read; an
///   item whose address is blank is skipped before it counts. Each title is
///   cut to [kHomeFeedMaxTitleUnits] UTF-16 units ([homeFeedTitleOf]), its
///   addresses as the plugin sent them.
///
/// It reads no item past the cut, and no other section past its name. What
/// it reads fails as its siblings' does (M19): the plugin's error passes
/// through, which the provider fails the call with; home data that is no
/// object fails, as does an item of the section that is no object.
Object? parseSkyStreamHomeSection(Object? value, String key) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! Map) throw const FormatException('home data is no object');
  final wanted = sectionNameOf(key);
  for (final MapEntry(key: name, value: section) in data.entries) {
    if (section is! List || sectionNameOf('$name') != wanted) continue;
    return _addressedItems(section, most: kHomeSectionMaxItems);
  }
  return null;
}

/// `search`'s answer: the items, capped. An answer that is no list has none.
Object? parseSkyStreamSearch(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! List) return <MultimediaItem>[];
  return _items(data);
}

/// `load`'s answer: the item, as [SkyStreamLoaded]. Details that are no
/// object fail.
Object? parseSkyStreamLoad(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! Map) throw const FormatException('details are no object');
  final json = Map<String, dynamic>.from(data);
  final noUrl = json['url'] == null || json['url'].toString().isEmpty;
  // v2 set the address asked for here. MultimediaItem.fromJson reads it
  // unless the item is TMDB-shaped, so a placeholder tells which it did.
  if (noUrl) json['url'] = _askedUrl;
  final item = MultimediaItem.fromJson(json);
  return SkyStreamLoaded(item, needsUrl: noUrl && item.url == _askedUrl);
}

/// `loadStreams`' answer: the streams, capped, with their special addresses
/// decoded, still to resolve. An answer that is no list has none.
Object? parseSkyStreamStreams(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! List) return <SkyStreamPendingStream>[];
  return <SkyStreamPendingStream>[
    for (final raw in _capped(data, kSkyStreamMaxStreams)) _pendingStream(raw),
  ];
}

/// `getProviders`' answer: the sub-providers, skipping entries that are no
/// object and those with no id. An answer that is no list has none.
Object? parseSkyStreamProviders(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  if (data is! List) return <SkyStreamSubProvider>[];
  return parseSkyStreamSubProviders(data);
}

/// `getSettings`' answer, a list or `{settings: [...]}`: its first 100
/// entries, skipping those that are no object and those with no key.
Object? parseSkyStreamSettings(Object? value) {
  final data = _unwrap(value);
  if (data is SkyStreamPluginError) return data;
  final Object? raw = data is Map && data['settings'] is List
      ? data['settings']
      : data;
  return readSkyStreamFields(raw);
}

/// [value] unwrapped as v2's `invokeAsync` unwrapped it: its data, or the
/// plugin's error. A `success`, `errorCode` or `message` of the wrong type
/// throws, as v2's casts did.
Object? _unwrap(Object? value) {
  debugSkyStreamParses++;
  var result = value;
  if (result is String) {
    try {
      result = jsonDecode(result);
    } on FormatException {
      // Text that is no JSON is the answer as it is.
    }
  }
  if (result is! Map) return result;
  final success = (result['success'] ?? false) as bool;
  if (success) return result['data'];
  return SkyStreamPluginError(
    (result['errorCode'] ?? 'UNKNOWN_ERROR') as String,
    (result['message'] ?? 'An unexpected plugin error occurred') as String,
  );
}

List<MultimediaItem> _items(List<dynamic> list) => [
  for (final raw in _capped(list, kSkyStreamMaxItems))
    MultimediaItem.fromJson(
      Map<String, dynamic>.from(raw as Map<dynamic, dynamic>),
    ),
];

/// The first [most] of [list]'s items whose address is not blank, among the
/// first [kSkyStreamMaxItems] that [_items] would read, each title cut as
/// Home's feed keeps it ([homeFeedTitleOf]).
List<MultimediaItem> _addressedItems(List<dynamic> list, {required int most}) {
  final items = <MultimediaItem>[];
  for (final raw in list.take(kSkyStreamMaxItems)) {
    final item = MultimediaItem.fromJson(
      Map<String, dynamic>.from(raw as Map<dynamic, dynamic>),
    );
    if (item.url.trim().isEmpty) continue;
    items.add(
      item.title.length <= kHomeFeedMaxTitleUnits
          ? item
          : item.copyWith(title: homeFeedTitleOf(item.title)),
    );
    if (items.length == most) break;
  }
  return items;
}

List<dynamic> _capped(List<dynamic> list, int most) =>
    list.length > most ? list.sublist(0, most) : list;

SkyStreamPendingStream _pendingStream(Object? raw) {
  final json = Map<String, dynamic>.from(raw as Map<dynamic, dynamic>);
  final headers = json['headers'] != null
      ? Map<String, String>.from(json['headers'] as Map<dynamic, dynamic>)
      : null;
  final address = parseSkyStreamAddress(json['url'] as String, headers);
  final subtitles = json['subtitles'] as List<dynamic>?;
  return SkyStreamPendingStream(
    address: address,
    source: (json['source'] as String?) ?? 'Auto',
    quality: parseStreamQuality(json['quality']),
    headers: headers,
    subtitles: subtitles == null
        ? null
        : [for (final entry in subtitles) _pendingSubtitle(entry, headers)],
    drmKid: json['drmKid'] as String?,
    drmKey: json['drmKey'] as String?,
    licenseUrl: json['licenseUrl'] as String?,
  );
}

SkyStreamPendingSubtitle _pendingSubtitle(
  Object? raw,
  Map<String, String>? headers,
) {
  final file = SubtitleFile.fromJson(
    Map<String, dynamic>.from(raw as Map<dynamic, dynamic>),
  );
  return SkyStreamPendingSubtitle(
    file,
    parseSkyStreamAddress(file.url, headers),
  );
}

/// Stands for the address `load` was asked for, which the worker does not
/// know. No plugin's own address can be it: it is set only for an item that
/// named none.
const _askedUrl = '\u0000';
