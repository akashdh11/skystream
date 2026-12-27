/// CloudStream's answers as SkyStream's entities: v2's mapping
/// (`CloudStreamProvider.details` and its helpers), ported into top-level
/// parsers that run in the engine client's worker, on the decoded `result`
/// (plan 2F-3, Ruling 2F-9; Review Focus 5).
///
/// A parser knows only the answer, not which call asked: the provider's name,
/// its id and the address asked for are applied on the main isolate by
/// [finishCloudStreamDetails], [stampCloudStreamItems] and
/// [CloudStreamPendingLinks.toLinks], which are cheap.
library;

import 'dart:isolate';

import 'package:html_unescape/html_unescape.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import '../model/same_entries.dart';
import 'cloudstream_ids.dart';

/// The most items a list answer keeps, and a home section.
const int kCloudStreamMaxItems = 5000;

/// The most streams a `loadLinks` answer keeps.
const int kCloudStreamMaxStreams = 200;

/// The most episodes a `load` answer keeps.
const int kCloudStreamMaxEpisodes = 20000;

/// The name of the isolate a parser last ran in, for tests: a test that reads
/// it from inside a worker-like isolate proves the parse ran there.
@visibleForTesting
String? debugCloudStreamParsedOn;

/// A search answer: its items, and whether the plugin has another page.
@immutable
final class CloudStreamItems {
  const CloudStreamItems(this.items, this.hasNext);
  final List<MultimediaItem> items;
  final bool hasNext;
}

/// One home section: its name, its items, whether its pictures are wide and
/// whether it goes on. Equal by all four, the items in their order, so that a
/// [CloudStreamHomePart] is equal by its sections.
@immutable
final class CloudStreamHomeSection {
  const CloudStreamHomeSection(
    this.name,
    this.items, {
    this.widePictures = false,
    this.hasNext = false,
  });
  final String name;
  final List<MultimediaItem> items;

  /// Whether the extension marked the list as one of wide pictures
  /// (CloudStream's `isHorizontalImages`): backdrops or episode stills, not
  /// posters.
  final bool widePictures;

  /// Whether the extension has another page of it after this one, which
  /// `CloudStreamProvider.homePage` asks for.
  final bool hasNext;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloudStreamHomeSection &&
          other.name == name &&
          other.widePictures == widePictures &&
          other.hasNext == hasNext &&
          sameEntries(other.items, items);

  @override
  int get hashCode =>
      Object.hash(name, widePictures, hasNext, Object.hashAll(items));
}

/// A home answer as the engine sent it: the sections that came, and why one
/// did not.
@immutable
final class CloudStreamHomeAnswer {
  const CloudStreamHomeAnswer(this.sections, {this.error});

  /// The sections that did not fail and have items, in the engine's order.
  final List<CloudStreamHomeSection> sections;

  /// Why the first section that failed did, in the extension's or the engine's
  /// words, or null when none failed. As they came, so they can hold an address
  /// with a key: only `CloudStreamRuntime.failureInAnswer` reads them.
  final String? error;
}

/// What one request of a provider's home answered, as
/// `CloudStreamProvider.homeSections` gives it (Ruling 3D-11). Equal by
/// request and sections.
@immutable
final class CloudStreamHomePart {
  const CloudStreamHomePart(this.request, this.sections);

  /// The request's place in the provider's section order, from 0.
  final int request;

  /// The sections it answered, named as `getHome` names them.
  final List<CloudStreamHomeSection> sections;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloudStreamHomePart &&
          other.request == request &&
          sameEntries(other.sections, sections);

  @override
  int get hashCode => Object.hash(request, Object.hashAll(sections));

  /// Its request, and each section's name and count, with a "+" when it goes
  /// on: no title's address, and an address in a name cut to its host.
  @override
  String toString() {
    final named = [
      for (final section in sections)
        '${redactAddresses(section.name)} '
            '(${section.items.length}${section.hasNext ? '+' : ''})',
    ];
    return 'CloudStreamHomePart($request, [${named.join(', ')}])';
  }
}

/// A `loadLinks` answer as the runtime serves it: the streams, and whether the
/// plugin's own screen took Play (not a failure, Ruling 2F-9).
@immutable
final class CloudStreamLinks {
  const CloudStreamLinks(this.streams, {this.screenTookPlay = false});
  final List<StreamResult> streams;
  final bool screenTookPlay;
}

/// A subtitle as the plugin sent it. One that needs [headers] goes through the
/// local proxy, which is on the main isolate, so it waits there.
@immutable
final class CloudStreamPendingSubtitle {
  const CloudStreamPendingSubtitle({
    required this.url,
    required this.lang,
    this.headers,
  });
  final String url;
  final String lang;

  /// The headers its address needs, or null.
  final Map<String, String>? headers;
}

/// What a `loadLinks` answer parsed to, before its subtitles are resolved and
/// the provider's name is known.
@immutable
final class CloudStreamPendingLinks {
  const CloudStreamPendingLinks(
    this.streams,
    this.subtitles,
    this.screenTookPlay,
    this.partialError,
  );

  /// The streams, capped, with no subtitles and the default provider name.
  final List<StreamResult> streams;
  final List<CloudStreamPendingSubtitle> subtitles;

  /// No links, and the plugin's full-screen window took the Play.
  final bool screenTookPlay;

  /// Set when some links were left out for having no address. It holds no
  /// part of the answer.
  final String? partialError;

  /// The links for [providerName], each with [subtitles] (the pending ones,
  /// resolved).
  CloudStreamLinks toLinks({
    required String providerName,
    List<SubtitleFile> subtitles = const [],
  }) => CloudStreamLinks([
    for (final stream in streams)
      stream.copyWith(providerName: providerName, subtitles: subtitles),
  ], screenTookPlay: screenTookPlay);
}

/// A search's answer: `{items, hasNext}`, the items capped.
CloudStreamItems parseCloudStreamItems(Map<String, dynamic> result) {
  _ran();
  return CloudStreamItems(_items(result['items']), result['hasNext'] == true);
}

/// A home answer,
/// `{sections: [{name, items, horizontalImages, hasNext, error?}]}`:
/// each section that did not fail and has items, in the engine's order, its
/// items capped, and the first failure's words. The engine never fails the call
/// for a section that threw: it says so in the section's `error`. Items carry no
/// provider, like SkyStream plugins' home items.
/// A section with no name has the empty one: v2 named it for the provider,
/// which the runtime does. Its pictures are wide, and it goes on, only when
/// the engine says a plain true; an older engine says nothing.
CloudStreamHomeAnswer parseCloudStreamHome(Map<String, dynamic> result) {
  _ran();
  final sections = <CloudStreamHomeSection>[];
  String? failed;
  for (final section in _maps(result['sections'])) {
    if (section['error'] case final error?) {
      failed ??= '$error';
      continue;
    }
    final items = _items(section['items']);
    if (items.isEmpty) continue;
    sections.add(
      CloudStreamHomeSection(
        section['name'] as String? ?? '',
        items,
        widePictures: section['horizontalImages'] == true,
        hasNext: section['hasNext'] == true,
      ),
    );
  }
  return CloudStreamHomeAnswer(sections, error: failed);
}

/// `load`'s answer as an item: everything CloudStream's details page shows
/// that SkyStream has a place for. The item's address is the one the plugin
/// echoed and its provider is unset; its recommendations all stay, each with
/// the plugin that answered as its `provider`. [finishCloudStreamDetails]
/// puts those right. [now] is when a next airing counts as passed.
MultimediaItem parseCloudStreamDetails(
  Map<String, dynamic> result, {
  DateTime? now,
}) {
  _ran();
  final type = cloudStreamContentType(result['type'] as String?);
  final title = result['name'] as String? ?? '';
  final episodes = <Episode>[];

  final dataUrl = (result['dataUrl'] as String?)?.trim();
  final magnet = result['magnet'] as String? ?? result['torrent'] as String?;
  // A blank data URL is a film not out yet (CloudStream marks it coming
  // soon): nothing to play.
  if (dataUrl != null && dataUrl.isNotEmpty) {
    episodes.add(
      Episode(
        name: title,
        url: CloudStreamTokens.episode(dataUrl),
        season: 1,
        episode: 1,
      ),
    );
  } else if (magnet != null) {
    episodes.add(
      Episode(
        name: title,
        url: CloudStreamTokens.torrent(magnet),
        season: 1,
        episode: 1,
      ),
    );
  } else {
    // The engine hands subs and dubs over as one list. Each kind is counted by
    // itself, as CloudStream counts them, or the first dub of a show with 12
    // subs would be episode 13.
    final places = <DubStatus, int>{};
    final entries = [
      ..._maps(result['episodes'], limit: kCloudStreamMaxEpisodes),
    ];
    final numbered = {
      for (final entry in entries)
        if (_numberOf(entry) case final number?)
          (_seasonOf(entry), number, _dubStatus(entry)),
    };
    for (final (index, entry) in entries.indexed) {
      final dub = _dubStatus(entry);
      final place = (places[dub] ?? 0) + 1;
      places[dub] = place;
      // v2 counted the whole list through.
      final inV2 = (_seasonOf(entry), index + 1, dub);
      episodes.add(
        _episode(
          entry,
          dub,
          place,
          v2Number: numbered.contains(inV2) ? null : index + 1,
        ),
      );
    }
  }

  final poster = _text(result['posterUrl']);
  final background = _text(result['backgroundPosterUrl']);
  final syncIds = <String, String>{
    for (final entry in ((result['syncIds'] as Map?) ?? const {}).entries)
      '${entry.key}': '${entry.value}',
  };
  final imdb = syncIds['imdb'];

  return MultimediaItem(
    title: title,
    url: result['url'] as String? ?? '',
    // CloudStream shows the background when there is no poster.
    posterUrl: poster ?? background ?? '',
    bannerUrl: background,
    logoUrl: _text(result['logoUrl']),
    description: _decode(result['plot'] as String?),
    contentType: type,
    headers: _stringMap(result['posterHeaders']),
    year: (result['year'] as num?)?.toInt(),
    score: (result['score'] as num?)?.toDouble(),
    duration: (result['duration'] as num?)?.toInt(),
    status: switch (result['showStatus']) {
      'Completed' => ShowStatus.completed,
      'Ongoing' => ShowStatus.ongoing,
      _ => ShowStatus.unknown,
    },
    tags: [...?(result['tags'] as List?)?.whereType<String>()],
    contentRating: _text(result['contentRating']),
    isAdult: _isAdult(result['type']),
    cast: [for (final actor in _maps(result['actors'])) _actor(actor)],
    trailers: [
      for (final trailer in _maps(result['trailers']))
        if (_text(trailer['url']) != null) _trailer(trailer),
    ],
    recommendations: [
      for (final rec in _maps(
        result['recommendations'],
        limit: kCloudStreamMaxItems,
      ))
        if (rec['url'] is String)
          _searchItem(
            rec,
            provider: rec['apiName'] is String
                ? rec['apiName'] as String
                : null,
          ),
    ],
    syncData: syncIds.isEmpty ? null : syncIds,
    tmdbId: int.tryParse(syncIds['tmdb'] ?? ''),
    imdbId: imdb != null && RegExp(r'^tt\d{6,}$').hasMatch(imdb) ? imdb : null,
    nextAiring: _nextAiring(result['nextAiring'], now ?? DateTime.now()),
    comingSoon: result['comingSoon'] == true,
    seasonNames: [
      for (final season in _maps(result['seasonNames']))
        if (season['season'] is num) SeasonName.fromJson(season),
    ],
    episodes: episodes,
  );
}

/// [parsed], as [parseCloudStreamDetails] left it, for the provider named
/// [providerName] whose id is [packageName]: [url] is the address asked for,
/// not the one the plugin echoed (history and the details screen are keyed by
/// it), and a title lists its recommendations from its own plugin only, and a
/// tap opens them with it.
MultimediaItem finishCloudStreamDetails(
  MultimediaItem parsed, {
  required String url,
  required String packageName,
  required String providerName,
}) => parsed.copyWith(
  url: url,
  provider: packageName,
  recommendations: [
    for (final rec in parsed.recommendations ?? const <MultimediaItem>[])
      if (rec.provider == providerName) rec.copyWith(provider: packageName),
  ],
);

/// [items], each with the provider [packageName] (search results carry it;
/// home items do not).
List<MultimediaItem> stampCloudStreamItems(
  List<MultimediaItem> items,
  String packageName,
) => [for (final item in items) item.copyWith(provider: packageName)];

/// `loadLinks`' answer: its streams, capped, with the label, adaptive quality,
/// headers and DRM fields v2 gave them, and the type and interceptor the
/// extension gave the link. A link with no address is left out.
CloudStreamPendingLinks parseCloudStreamLinks(Map<String, dynamic> result) {
  _ran();
  final raw = _maps(result['links']);
  final streams = <StreamResult>[];
  var skipped = 0;
  for (final link in raw) {
    if (link['url'] is! String) {
      skipped++;
      continue;
    }
    if (streams.length >= kCloudStreamMaxStreams) break;
    final drm = link['drm'] as Map?;
    streams.add(
      StreamResult(
        url: link['url'] as String,
        source: _label(link),
        quality: _adaptiveQuality(link),
        headers: _headers(link),
        drmKid: drm?['kid'] as String?,
        drmKey: drm?['key'] as String?,
        licenseUrl: drm?['licenseUrl'] as String?,
        drmKind: _drmKind(drm?['uuid']),
        mediaType: switch (link['type']) {
          'M3U8' => 'hls',
          'DASH' => 'dash',
          'VIDEO' => 'progressive',
          _ => null,
        },
        interceptorHandle: link['interceptor'] as String?,
      ),
    );
  }
  return CloudStreamPendingLinks(
    streams,
    [
      for (final sub in _maps(
        result['subtitles'],
        limit: kCloudStreamMaxStreams,
      ))
        if (sub['url'] is String)
          CloudStreamPendingSubtitle(
            url: sub['url'] as String,
            lang: sub['lang'] as String? ?? 'Unknown',
            headers: _stringMap(sub['headers']),
          ),
    ],
    raw.isEmpty && result['fullScreen'] == true,
    skipped == 0 ? null : '$skipped of ${raw.length} links had no address',
  );
}

void _ran() => debugCloudStreamParsedOn = Isolate.current.debugName;

/// The protection that a link's `uuid` stands for: the ID of its system, as
/// Android and DASH have it. Null for one that the player has no word for.
DrmKind? _drmKind(Object? uuid) => switch (uuid) {
  final String id => switch (id.trim().toLowerCase()) {
    'edef8ba9-79d6-4ace-a3c8-27dcd51d21ed' => DrmKind.widevine,
    '9a04f079-9840-4286-ab92-e65be0885f95' => DrmKind.playready,
    'e2719d58-a985-b3c9-781a-b030af78d30e' => DrmKind.clearKey,
    _ => null,
  },
  _ => null,
};

// -- v2's helpers, ported ------------------------------------------------------

final HtmlUnescape _unescape = HtmlUnescape();

/// DateTime's range, 100,000,000 days either side of 1970. A date beyond it
/// (nanoseconds where milliseconds were meant) is dropped rather than failing
/// the whole page.
const int _maxDateMs = 8640000000000000;

DubStatus _dubStatus(Map<String, dynamic> ep) =>
    switch ((ep['dub'] as String?)?.toLowerCase()) {
      'dubbed' => DubStatus.dubbed,
      'subbed' => DubStatus.subbed,
      _ => DubStatus.none,
    };

int? _numberOf(Map<String, dynamic> ep) => (ep['episode'] as num?)?.toInt();

int _seasonOf(Map<String, dynamic> ep) => (ep['season'] as num?)?.toInt() ?? 1;

/// [ep] as an episode of the kind [dub]. Without a number of its own it gets
/// its [place] among those of its kind, and says so, with its [v2Number]; it
/// then gets no name from that place, which can be another entry's the next
/// time.
Episode _episode(
  Map<String, dynamic> ep,
  DubStatus dub,
  int place, {
  required int? v2Number,
}) {
  final given = _numberOf(ep);
  final name = (ep['name'] as String?)?.trim() ?? '';
  final millis = (ep['date'] as num?)?.toInt();
  final airedAt = millis == null || millis.abs() > _maxDateMs
      ? null
      : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  return Episode(
    name: name.isEmpty && given != null
        ? 'Episode $given'
        : _unescape.convert(name),
    url: CloudStreamTokens.episode(ep['data'] as String),
    season: _seasonOf(ep),
    episode: given ?? place,
    numberIsPlace: given == null,
    v2Number: given == null ? v2Number : null,
    description: _decode(ep['description'] as String?),
    posterUrl: ep['posterUrl'] as String?,
    rating: (ep['score'] as num?)?.toDouble(),
    runtime: (ep['runTime'] as num?)?.toInt(),
    airedAt: airedAt,
    // The text the player's episode list shows.
    airDate: airedAt?.toIso8601String().substring(0, 10),
    dubStatus: dub,
  );
}

Actor _actor(Map<String, dynamic> actor) {
  final role = _text(actor['role']);
  final voice = actor['voiceActor'] is Map
      ? Map<String, dynamic>.from(actor['voiceActor'] as Map)
      : null;
  return Actor(
    name: actor['name'] as String? ?? '',
    image: _text(actor['image']),
    role: role ?? _text(actor['roleString']),
    roleIsEnum: role != null,
    voiceActor: voice == null
        ? null
        : Actor(
            name: voice['name'] as String? ?? '',
            image: _text(voice['image']),
          ),
  );
}

Trailer _trailer(Map<String, dynamic> trailer) {
  final referer = _text(trailer['referer']);
  final headers = _stringMap(trailer['headers']) ?? <String, String>{};
  if (referer != null &&
      !headers.keys.any((k) => k.toLowerCase() == 'referer')) {
    headers['Referer'] = referer;
  }
  return Trailer(
    url: (trailer['url'] as String).trim(),
    raw: trailer['raw'] == true,
    referer: referer,
    headers: headers.isEmpty ? null : headers,
  );
}

/// Seconds, as CloudStream sends it; gone once it has passed, as CloudStream
/// hides it.
NextAiring? _nextAiring(Object? value, DateTime now) {
  if (value is! Map) return null;
  final unixTime = (value['unixTime'] as num?)?.toInt();
  final episode = (value['episode'] as num?)?.toInt();
  if (unixTime == null ||
      episode == null ||
      unixTime.abs() > _maxDateMs ~/ 1000) {
    return null;
  }
  if (unixTime * 1000 <= now.millisecondsSinceEpoch) return null;
  return NextAiring(
    episode: episode,
    unixTime: unixTime,
    season: (value['season'] as num?)?.toInt(),
  );
}

String? _text(Object? value) {
  final text = value is String ? value.trim() : null;
  return text == null || text.isEmpty ? null : text;
}

String? _decode(String? text) => text == null ? null : _unescape.convert(text);

Map<String, String>? _stringMap(Object? value) {
  if (value is! Map || value.isEmpty) return null;
  return {for (final entry in value.entries) '${entry.key}': '${entry.value}'};
}

/// The entries of [value] that are objects, as maps, at most [limit].
List<Map<String, dynamic>> _maps(Object? value, {int? limit}) {
  final out = <Map<String, dynamic>>[];
  if (value is! List) return out;
  for (final entry in value) {
    if (limit != null && out.length >= limit) break;
    if (entry is Map) out.add(Map<String, dynamic>.from(entry));
  }
  return out;
}

/// A list's items, capped; an entry with no address is left out.
List<MultimediaItem> _items(Object? value, {int limit = kCloudStreamMaxItems}) {
  final items = <MultimediaItem>[];
  if (value is! List) return items;
  for (final entry in value) {
    if (items.length >= limit) break;
    if (entry is Map && entry['url'] is String) {
      items.add(_searchItem(Map<String, dynamic>.from(entry)));
    }
  }
  return items;
}

MultimediaItem _searchItem(Map<String, dynamic> item, {String? provider}) =>
    MultimediaItem(
      title: item['name'] as String? ?? '',
      url: item['url'] as String,
      posterUrl: item['posterUrl'] as String? ?? '',
      contentType: cloudStreamContentType(item['type'] as String?),
      provider: provider,
      year: (item['year'] as num?)?.toInt(),
      headers: (item['posterHeaders'] as Map?)?.cast<String, String>(),
      isAdult: _isAdult(item['type']),
    );

/// Whether CloudStream's own type says that a title is for adults. The type is a
/// film's otherwise ([cloudStreamContentType]), so it is kept beside it.
bool _isAdult(Object? type) => type == 'NSFW';

/// "Server · 1080p". SkyStream reads the quality back from this label.
String _label(Map<String, dynamic> link) {
  final name = (link['name'] as String?)?.trim().isNotEmpty == true
      ? link['name'] as String
      : link['source'] as String? ?? 'Link';
  final quality = (link['quality'] as num?)?.toInt() ?? 0;
  // CloudStream's Qualities.Unknown is 400, and 0 or less means none.
  final known = quality > 0 && quality != 400 && !name.contains('${quality}p');
  return known ? '$name · ${quality}p' : name;
}

/// `0` - adaptive - for an HLS link with no quality of its own: CloudStream
/// marks a master `Qualities.Unknown` (400) unless the extension says
/// otherwise, and the player lists its qualities. Null for anything else: a
/// known quality is in the label, and so is one the link's name states
/// ("... 360p", "... HD"), which it is ranked by as before.
int? _adaptiveQuality(Map<String, dynamic> link) {
  final quality = (link['quality'] as num?)?.toInt() ?? 0;
  final known = quality > 0 && quality != 400;
  return !known && link['type'] == 'M3U8' && !labelStatesQuality(_label(link))
      ? 0
      : null;
}

Map<String, String>? _headers(Map<String, dynamic> link) {
  final headers = <String, String>{
    ...?(link['headers'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
  };
  final referer = link['referer'] as String?;
  if (referer != null &&
      referer.isNotEmpty &&
      !headers.keys.any((k) => k.toLowerCase() == 'referer')) {
    headers['Referer'] = referer;
  }
  return headers.isEmpty ? null : headers;
}

/// CloudStream `TvType` to SkyStream's content type: a title's, or one a
/// provider says it has (`CloudStreamProviderInfo.types`).
MultimediaContentType cloudStreamContentType(String? type) => switch (type) {
  'TvSeries' ||
  'Cartoon' ||
  'AsianDrama' ||
  'Documentary' => MultimediaContentType.series,
  'Anime' || 'OVA' => MultimediaContentType.anime,
  'Live' => MultimediaContentType.livestream,
  'Movie' || 'AnimeMovie' || 'Torrent' || 'NSFW' => MultimediaContentType.movie,
  _ => MultimediaContentType.other,
};
