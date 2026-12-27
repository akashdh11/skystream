/// Stream and subtitle objects an add-on's `stream` and `subtitles` resources
/// return, read tolerantly (Ruling 2G-4): one wrongly typed field is absent,
/// and the stream or subtitle that carried it stays.
///
/// A stream's score, quality and words, and what its labels read, are worked
/// out once, when it is made (see [StremioStream]); the labels, the ranking
/// and the player's results are in `stremio_ranking.dart` and
/// `stremio_sources.dart`. Its label text is cut to its caps when it is read
/// (Ruling 2G-33), so every pattern here reads a bounded text, and each is
/// linear in it besides.
library;

import 'package:sky_core/sky_core.dart' show ExtensionId;

import 'stremio_json.dart';
import 'stremio_manifest.dart' show StremioParser;
import 'stremio_ranking.dart'
    show LinkFacts, StremioDerived, deriveStremioStream;

/// The most streams an answer keeps. The rest are dropped, silently.
const int kStremioMaxStreams = 500;

/// The most subtitles an answer keeps: a `subtitles` answer's list, and across
/// all the streams of a `stream` answer together. The rest are dropped,
/// silently.
const int kStremioMaxSubtitles = 500;

/// The most `sources` (trackers and DHT nodes) a stream keeps. The rest are
/// dropped, silently.
const int kStremioMaxSourcesPerStream = 100;

// Text caps (Ruling 2G-4, as Ruling 2G-33 amends it): tolerance keeps more of
// what add-ons send, never unbounded text. Each field is cut to its cap, in
// UTF-16 code units, when it is read, on a boundary that splits no surrogate
// pair. Real labels are a few hundred characters; the caps bound every
// pattern that reads them, the dedupe keys' text, the words a stream keeps
// from its text fields, and their share of what a kept answer weighs. Its
// address is never cut (Ruling 2G-34: one cut short is no address), and its
// decoded path still feeds its words: bounded by the body cap, and within
// what the cache weighs a stream answer (4 times its body).

/// The most of a stream's `name` kept.
const int kStremioMaxStreamNameLength = 256;

/// The most of a stream's `title`, and of its `description`, kept.
const int kStremioMaxStreamTextLength = 4096;

/// The most of a stream's file name (`behaviorHints.filename`) kept.
const int kStremioMaxStreamFilenameLength = 512;

/// The most of each of a subtitle's text fields kept: its id, its language
/// and its release. Its address is kept whole: one cut short is no address.
const int kStremioMaxSubtitleFieldLength = 256;

/// One subtitle an add-on offers, from its `subtitles` resource or inside a
/// stream.
final class StremioSubtitle {
  const StremioSubtitle({
    required this.id,
    required this.url,
    required this.lang,
    this.release,
  });

  final String id;
  final String url;
  final String lang;

  /// The release the subtitle was made for, when the add-on names it: the
  /// OpenSubtitles add-on does, beside the plain Stremio fields.
  final String? release;

  /// Reads a subtitle; null when its address does not start with `http`.
  /// [index] and [addonName] make the id of one that has none,
  /// `<addonName>-<lang>-<index>`; a language left out is `en`.
  ///
  /// The id, the language and the release are each cut to
  /// [kStremioMaxSubtitleFieldLength]; the address is kept whole. A made id
  /// cuts its name and language parts instead, keeping its index whole
  /// ([_madeId]).
  static StremioSubtitle? fromJson(
    Map<String, Object?> json, {
    required String addonName,
    required int index,
  }) {
    final url = asString(json['url'])?.trim() ?? '';
    if (!url.startsWith('http')) return null;
    final lang = (asString(json['lang']) ?? 'en').trim();
    return StremioSubtitle(
      id:
          asString(json['id'], max: kStremioMaxSubtitleFieldLength) ??
          _madeId(addonName, lang, index),
      url: url,
      lang: cutText(lang.isEmpty ? 'en' : lang, kStremioMaxSubtitleFieldLength),
      release: _release(json),
    );
  }

  /// The most of the add-on's name, and of the language, a made id keeps.
  static const _madeIdNameLength = 128;
  static const _madeIdLangLength = 64;

  /// The id of a subtitle that has none, `<addonName>-<lang>-<index>`, with
  /// the name and the language cut ([_madeIdNameLength], [_madeIdLangLength])
  /// and the index kept whole: it is what tells the add-on's subtitles apart
  /// (Ruling 2G-35). With two dashes and an index of at most 19 digits, the
  /// id stays within [kStremioMaxSubtitleFieldLength]. A name and a language
  /// of usual lengths make v2's id.
  static String _madeId(String addonName, String lang, int index) =>
      '${cutText(addonName, _madeIdNameLength)}-'
      '${cutText(lang, _madeIdLangLength)}-$index';

  /// The release [json] names, else its file without the extension, cut to
  /// [kStremioMaxSubtitleFieldLength].
  static String? _release(Map<String, Object?> json) {
    final release = asString(json['movieReleaseName'])?.trim();
    if (release != null && release.isNotEmpty) {
      return cutText(release, kStremioMaxSubtitleFieldLength);
    }
    final file = asString(json['subtitleFileName'])?.trim();
    if (file == null || file.isEmpty) return null;
    final dot = file.lastIndexOf('.');
    return cutText(
      dot > 0 ? file.substring(0, dot) : file,
      kStremioMaxSubtitleFieldLength,
    );
  }
}

/// How a stream plays.
enum StremioStreamKind { torrent, direct, youtube, external, unknown }

/// One result an add-on offers for a title.
final class StremioStream {
  /// Makes a stream and works out, once, what ranking reads ([qualityScore],
  /// [score], [words] and [numbers]) and what its labels read ([isHdr],
  /// [isCam], [seeders], [sizeBytes] and [providerName]). So every way of
  /// making one has them, the parser's, a test's, a debrid copy's, and no
  /// pattern runs over its text when it is ranked or labelled.
  StremioStream({
    required ExtensionId addon,
    required String addonName,
    String manifestId = '',
    String? url,
    String? infoHash,
    int? fileIdx,
    String? ytId,
    String? externalUrl,
    String? name,
    String? title,
    String? description,
    List<String> sources = const [],
    Map<String, String>? proxyHeaders,
    String? bingeGroup,
    int? videoSize,
    String? filename,
    List<StremioSubtitle> subtitles = const [],
    ({String magnet, String? filename})? madeFrom,
  }) : this._(
         addon: addon,
         addonName: addonName,
         manifestId: manifestId,
         url: url,
         infoHash: infoHash,
         fileIdx: fileIdx,
         ytId: ytId,
         externalUrl: externalUrl,
         name: name,
         title: title,
         description: description,
         sources: sources,
         proxyHeaders: proxyHeaders,
         bingeGroup: bingeGroup,
         videoSize: videoSize,
         filename: filename,
         subtitles: subtitles,
         madeFrom: madeFrom,
         derived: _derive(
           addonName: addonName,
           name: name,
           title: title,
           description: description,
           filename: filename,
           url: url,
           isDirect:
               _kindOf(infoHash, url, ytId, externalUrl) ==
               StremioStreamKind.direct,
           videoSize: videoSize,
         ),
       );

  StremioStream._({
    required this.addon,
    required this.addonName,
    required this.manifestId,
    required this.url,
    required this.infoHash,
    required this.fileIdx,
    required this.ytId,
    required this.externalUrl,
    required this.name,
    required this.title,
    required this.description,
    required this.sources,
    required this.proxyHeaders,
    required this.bingeGroup,
    required this.videoSize,
    required this.filename,
    required this.subtitles,
    required this.madeFrom,
    required StremioDerived derived,
  }) : facts = derived.facts,
       score = derived.score,
       words = derived.words,
       numbers = derived.numbers,
       providerName = derived.providerName,
       scope = manifestId.isNotEmpty ? manifestId : addon.label;

  static StremioDerived _derive({
    required String addonName,
    required String? name,
    required String? title,
    required String? description,
    required String? filename,
    required String? url,
    required bool isDirect,
    required int? videoSize,
  }) => deriveStremioStream(
    text: _textOf(name, title, description, filename),
    url: url,
    isDirect: isDirect,
    videoSize: videoSize,
    name: name,
    addonName: addonName,
  );

  /// What the label text, and [videoSize], say of the stream. Worked out when
  /// the stream is made; the getters below read it.
  final LinkFacts facts;

  /// The resolution the text names (2160, 1440, or its own lines), else 0.
  int get qualityScore => facts.height ?? 0;

  /// The ranking score: v2's, with no HDR bonus. Worked out when the stream
  /// is made.
  final int score;

  /// The distinctive lower-case words of the stream's labels, file name and
  /// address path, for the title check in ranking. Worked out when the stream
  /// is made.
  final Set<String> words;

  /// The standalone digit runs (`\b\d+\b`) of that same text, for the year
  /// check in ranking. Worked out when the stream is made.
  final Set<String> numbers;

  /// Whether the label text carries a cached-debrid tag such as `[RD+]`.
  bool get isCachedDebrid => facts.isCached;

  /// Whether the label text names HDR (HDR10, Dolby Vision, DV...).
  bool get isHdr => facts.isHdr;

  /// Whether the label text names a CAM, telesync or screener rip.
  bool get isCam => facts.isCam;

  /// The seeders the label text counts (`👤 42`, `seeders: 42`), or null.
  int? get seeders => facts.seeders;

  /// [videoSize] when positive, else the first `<n> GB|MB|GiB|MiB` in the
  /// label text, in bytes, or null.
  int? get sizeBytes => facts.bytes;

  /// The provider or scraper [name] names inside a multi-provider add-on
  /// (MovieUrn, MoviesLedge, LyraMovies...), or null when the stream only
  /// names the add-on itself. QRSVerse-style bridges put the real source in
  /// `name`. Worked out when the stream is made, from the first
  /// [kStremioMaxStreamNameLength] characters of [name].
  final String? providerName;

  /// What groups a stream with the others of its add-on: the manifest id when
  /// there is one, so two installs of one add-on share it, as v2's `addonId`
  /// did. With no manifest id it is the add-on's host label (Ruling 2G-18),
  /// not v2's full address: two id-less add-ons on one host count as one,
  /// where v2 kept them apart, and no address, which can hold a person's key,
  /// is in it. [dedupeKey] and the ranking's "names a different film" rule
  /// both use it. Worked out when the stream is made.
  final String scope;

  /// The add-on that served the stream.
  final ExtensionId addon;
  final String addonName;

  /// The manifest id of [addon], or empty when it has none. [dedupeKey] folds
  /// by it.
  final String manifestId;

  final String? url;
  final String? infoHash;
  final int? fileIdx;
  final String? ytId;
  final String? externalUrl;

  final String? name;
  final String? title;
  final String? description;

  /// Torrent trackers and DHT nodes the add-on advertises (`tracker:udp://…`).
  final List<String> sources;

  final Map<String, String>? proxyHeaders;
  final String? bingeGroup;
  final int? videoSize;
  final String? filename;
  final List<StremioSubtitle> subtitles;

  /// The torrent a debrid copy was made from (`StreamResult.madeFrom`), or null.
  /// No add-on sends it, and it is never logged.
  final ({String magnet, String? filename})? madeFrom;

  /// Reads a stream from [json] for [addon] and its [addonName].
  ///
  /// Fields are read as v2's meta read them (Ruling 2G-4, 2G-17). The ones
  /// that say what a stream is or where it is (`infoHash`, `ytId`, `url`,
  /// `externalUrl`) only from a string, since a number is no hash or address.
  /// The numeric ones (`fileIdx`, `videoSize`) as a whole number, a number
  /// or a numeric string alike (`"2"` is 2, `"two"` is absent). Labels and
  /// header values read a number as its text. A field of any other type is
  /// absent.
  ///
  /// The labels are cut to their caps as they are read (Ruling 2G-33): the
  /// name to [kStremioMaxStreamNameLength], the title and the description to
  /// [kStremioMaxStreamTextLength], the file name to
  /// [kStremioMaxStreamFilenameLength], and each subtitle's text fields to
  /// [kStremioMaxSubtitleFieldLength]. The constructor cuts nothing: what it
  /// is given was read already, or is a test's.
  ///
  /// [maxSubtitles] is how many of the stream's subtitles may be kept (the
  /// rest of the answer's budget); [manifestId] is [addon]'s manifest id.
  static StremioStream fromJson(
    Map<String, Object?> json, {
    required ExtensionId addon,
    required String addonName,
    String manifestId = '',
    int maxSubtitles = kStremioMaxSubtitles,
  }) {
    final hints = asMap(json['behaviorHints']) ?? const <String, Object?>{};

    Map<String, String>? headers;
    final request = asMap(asMap(hints['proxyHeaders'])?['request']);
    if (request != null) {
      final map = <String, String>{};
      request.forEach((key, value) {
        final text = asString(value);
        if (text != null) map[key] = text;
      });
      if (map.isNotEmpty) headers = map;
    }

    final subtitles = <StremioSubtitle>[];
    final rawSubs = asList(json['subtitles']);
    if (rawSubs != null) {
      for (var i = 0; i < rawSubs.length; i++) {
        if (subtitles.length >= maxSubtitles) break;
        final map = asMap(rawSubs[i]);
        if (map == null) continue;
        final sub = StremioSubtitle.fromJson(
          map,
          addonName: addonName,
          index: i,
        );
        if (sub != null) subtitles.add(sub);
      }
    }

    final sources = <String>[];
    for (final entry in asList(json['sources']) ?? const <Object?>[]) {
      if (sources.length >= kStremioMaxSourcesPerStream) break;
      if (entry is String && entry.isNotEmpty) sources.add(entry);
    }

    return StremioStream(
      addon: addon,
      addonName: addonName,
      manifestId: manifestId,
      // Direct links occasionally hide inside behaviorHints.
      url: _firstHttpUrl([json['url'], hints['directUrl'], hints['url']]),
      infoHash: asTextOnly(json['infoHash'])?.toLowerCase(),
      fileIdx: asInt(json['fileIdx']),
      ytId: asTextOnly(json['ytId']),
      externalUrl: _firstHttpUrl([json['externalUrl'], hints['externalUrl']]),
      name: asString(json['name'], max: kStremioMaxStreamNameLength),
      title: asString(json['title'], max: kStremioMaxStreamTextLength),
      description: asString(
        json['description'],
        max: kStremioMaxStreamTextLength,
      ),
      sources: sources,
      proxyHeaders: headers,
      bingeGroup: asString(hints['bingeGroup']),
      videoSize: asInt(hints['videoSize']),
      filename: asString(
        hints['filename'],
        max: kStremioMaxStreamFilenameLength,
      ),
      subtitles: subtitles,
    );
  }

  /// The first of [candidates] that is an http(s) address; `//` becomes
  /// `https:`. `magnet:`, `rtmp:`, `stremio:` and the rest are skipped.
  static String? _firstHttpUrl(List<Object?> candidates) {
    for (final candidate in candidates) {
      final value = candidate is String ? candidate.trim() : '';
      if (value.isEmpty) continue;
      if (value.startsWith('//')) return 'https:$value';
      if (value.startsWith('http://') || value.startsWith('https://')) {
        return value;
      }
    }
    return null;
  }

  /// A torrent when there is an info hash, else direct when there is an
  /// address, else YouTube, else external, else unknown.
  StremioStreamKind get kind => _kindOf(infoHash, url, ytId, externalUrl);

  static StremioStreamKind _kindOf(
    String? infoHash,
    String? url,
    String? ytId,
    String? externalUrl,
  ) {
    if ((infoHash ?? '').isNotEmpty) return StremioStreamKind.torrent;
    if ((url ?? '').isNotEmpty) return StremioStreamKind.direct;
    if ((ytId ?? '').isNotEmpty) return StremioStreamKind.youtube;
    if ((externalUrl ?? '').isNotEmpty) return StremioStreamKind.external;
    return StremioStreamKind.unknown;
  }

  bool get isTorrent => kind == StremioStreamKind.torrent;
  bool get isDirect => kind == StremioStreamKind.direct;
  bool get isPlayable => isTorrent || isDirect;

  /// Deep links into a streaming service or YouTube. They cannot play in the
  /// app, but they must still do something when tapped: opening the service
  /// is the point of those add-ons.
  bool get isExternal =>
      kind == StremioStreamKind.external || kind == StremioStreamKind.youtube;

  String? get launchUrl => switch (kind) {
    StremioStreamKind.external => externalUrl,
    StremioStreamKind.youtube => 'https://www.youtube.com/watch?v=$ytId',
    _ => null,
  };

  static String _textOf(
    String? name,
    String? title,
    String? description,
    String? filename,
  ) => [name ?? '', title ?? '', description ?? '', filename ?? ''].join(' ');

  /// The `tracker:` sources, less the prefix; `dht:` ones are ignored.
  List<String> get trackers => [
    for (final source in sources)
      if (source.startsWith('tracker:')) source.substring('tracker:'.length),
  ];

  /// `magnet:?xt=urn:btih:<hash>`, with `&dn=` the file or title, `&tr=` each
  /// tracker and `&so=<fileIdx>` (BEP 53's select-only: the file a season
  /// pack's row is for). Null with no info hash.
  String? get magnetUri {
    final hash = infoHash;
    if (hash == null || hash.isEmpty) return null;
    final buffer = StringBuffer('magnet:?xt=urn:btih:$hash');
    final display = filename ?? title ?? name;
    if (display != null && display.trim().isNotEmpty) {
      buffer.write('&dn=${Uri.encodeComponent(display.trim())}');
    }
    for (final tracker in trackers) {
      buffer.write('&tr=${Uri.encodeComponent(tracker)}');
    }
    if (fileIdx case final index?) buffer.write('&so=$index');
    return buffer.toString();
  }

  /// The key that folds the same link from the same add-on into one.
  ///
  /// Its first part is the manifest id when there is one, else the add-on's
  /// log label, as v2's was: two installs of one add-on fold their equal
  /// links, and no address, which can hold a person's key, is in the key.
  String get dedupeKey => [
    scope,
    url ?? '',
    infoHash ?? '',
    fileIdx?.toString() ?? '',
    name ?? '',
    description ?? title ?? '',
  ].join('|');
}

/// A parser for an answer from [addon]'s `stream` resource: a map whose
/// `streams` is a list, else null. A stream with nothing to play or open is
/// dropped, an entry that is not a map is skipped, and the first
/// [kStremioMaxStreams] kept are the answer.
///
/// The answer's streams share one budget of [kStremioMaxSubtitles] subtitles;
/// [manifestId] is the add-on's manifest id, which the streams' [dedupeKey]
/// folds by.
///
/// The closure captures only [addon], [addonName] and [manifestId].
StremioParser<List<StremioStream>> stremioStreamsParser(
  ExtensionId addon,
  String addonName, {
  String manifestId = '',
}) {
  return (Object? json) {
    final streams = asList(asMap(json)?['streams']);
    if (streams == null) return null;
    final out = <StremioStream>[];
    var subtitleBudget = kStremioMaxSubtitles;
    for (final entry in streams) {
      if (out.length >= kStremioMaxStreams) break;
      try {
        final map = asMap(entry);
        if (map == null) continue;
        final stream = StremioStream.fromJson(
          map,
          addon: addon,
          addonName: addonName,
          manifestId: manifestId,
          maxSubtitles: subtitleBudget,
        );
        if (stream.kind != StremioStreamKind.unknown) {
          out.add(stream);
          subtitleBudget -= stream.subtitles.length;
        }
      } on Object {
        // One bad entry must not sink the answer.
      }
    }
    return out;
  };
}

/// A parser for an answer from a `subtitles` resource: a map whose
/// `subtitles` is a list, else null. A subtitle whose address is not http is
/// dropped, and the first [kStremioMaxSubtitles] kept are the answer.
///
/// The closure captures only [addonName].
StremioParser<List<StremioSubtitle>> stremioSubtitlesParser(String addonName) {
  return (Object? json) {
    final subs = asList(asMap(json)?['subtitles']);
    if (subs == null) return null;
    final out = <StremioSubtitle>[];
    for (var i = 0; i < subs.length; i++) {
      if (out.length >= kStremioMaxSubtitles) break;
      try {
        final map = asMap(subs[i]);
        if (map == null) continue;
        final sub = StremioSubtitle.fromJson(
          map,
          addonName: addonName,
          index: i,
        );
        if (sub != null) out.add(sub);
      } on Object {
        // One bad entry must not sink the answer.
      }
    }
    return out;
  };
}
