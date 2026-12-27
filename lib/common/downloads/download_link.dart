/// What a row keeps of the link that one of our own downloads comes from (plan
/// 5B, R5; plan 5D, R1), or of what its link is to be like (plan 5D, R15).
library;

import 'package:flutter/foundation.dart' show immutable, setEquals;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, StreamResult;
import 'package:sky_data/sky_data.dart' show DownloadLink;
import 'package:sky_downloads/sky_downloads.dart'
    show NotReadable, SiteRules, StreamWish;
import 'package:skystream/common/downloads/link_problem.dart'
    show isTorrentLink, webAddressOf;
import 'package:skystream/common/downloads/made_up_list.dart';
import 'package:skystream/common/downloads/release_name.dart' show languagesOf;
import 'package:skystream/common/downloads/side_files.dart' show WantedSubtitle;
import 'package:skystream/common/downloads/stream_choice.dart'
    show heightOfLink;
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

/// The link of a download, as its row keeps it from the start to the end, so
/// that it can go on and be tried again.
///
/// **It can hold a login:** a token in the address, the site's own cookie or key
/// in the headers. No text of this class shows any of it. The cookies of a bot
/// check aren't in it: they are hours old when it is needed again, so whoever
/// hands the download over asks for today's.
@immutable
final class SavedLink {
  SavedLink({
    required this.address,
    required this.site,
    Map<String, String> headers = const {},
    this.provider,
    this.source,
    this.height,
    this.bytes,
    this.group,
    List<WantedSubtitle> subtitles = const [],
    this.isJustChosen = false,
    this.isStream = false,
    this.knowsTracks = false,
    this.rules,
    this.wish = const StreamWish(),
    this.madeFrom,
  }) : headers = Map.unmodifiable(headers),
       subtitles = List.unmodifiable(subtitles);

  /// What is kept of [link], or null when it leads to no web address. One of our
  /// own proxy's ends with this start of the app: the address behind it counts,
  /// with the headers that the proxy would send, those among them that it adds
  /// itself ([_asOurProxy]).
  ///
  /// [siteOf] names the site of an address. [checkCookies] are the names of the
  /// cookies that the site's bot check has given the app: an extension can have
  /// put them into the link, and they are left out.
  ///
  /// [isStream] says that the site has a list there. One that stands nowhere
  /// ([isMadeUp]) has to be read before ([madeUp]), or nothing is kept.
  /// [choice] is what to save of it, where the link itself doesn't say.
  static SavedLink? of(
    StreamResult link, {
    required String Function(Uri address) siteOf,
    Set<String> checkCookies = const {},
    int? bytes,
    List<WantedSubtitle> subtitles = const [],
    bool isJustChosen = false,
    bool isStream = false,
    MadeUpList? madeUp,
    StreamWish choice = const StreamWish(),
  }) {
    final address = madeUp?.first ?? webAddressOf(link);
    if (address == null || (madeUp == null && isMadeUp(link))) return null;
    final behind = LocalProxyService.unwrap(Uri.parse(link.url.trim()));
    final headers = {...?behind?.headers};
    for (final MapEntry(key: name, :value) in {...?link.headers}.entries) {
      headers
        ..removeWhere((other, _) => other.toLowerCase() == name.toLowerCase())
        ..[name] = value;
    }
    final rules = madeUp == null ? behind?.rules : null;
    return SavedLink(
      address: address,
      site: siteOf(address),
      headers: _withoutCookies(
        rules == null
            ? headers
            : _asOurProxy(headers, referer: rules.referer, isHd: rules.hdOn),
        checkCookies,
      ),
      provider: _said(link.providerName),
      source: _said(link.source),
      height: link.quality,
      bytes: bytes,
      group: link.bingeGroup,
      subtitles: subtitles,
      isJustChosen: isJustChosen,
      isStream: isStream || madeUp != null,
      rules: rules == null
          ? null
          : SiteRules(
              mirrors: rules.mirrorHosts,
              // Those of the bot check are its own site's alone.
              cookies: {...rules.keep}.difference(checkCookies),
              hasOwnReferer:
                  !_hasReferer(headers) &&
                  rules.referer == '${address.scheme}://${address.host}/',
            ),
      wish: StreamWish(
        named: heightOfLink(link),
        atMost: choice.atMost,
        room: choice.room,
        languages: choice.languages,
        showsAtMost: choice.showsAtMost,
      ),
      madeFrom: link.madeFrom,
    );
  }

  /// The link in [link], a row's, or null when there is none of ours: none at
  /// all, a task of v2's, or a damaged one.
  static SavedLink? read(DownloadLink? link) {
    if (link == null || link.holdsV2Task) return null;
    final data = link.data;
    if (data case {'address': final String text, 'site': final String site}) {
      final address = Uri.tryParse(text);
      final isWeb =
          address != null &&
          (address.isScheme('http') || address.isScheme('https')) &&
          address.host.isNotEmpty;
      final headers = _headersIn(data['headers']);
      // Without its headers it would be asked for as somebody else, and refused.
      if (!isWeb || headers == null) return null;
      T? maybe<T extends Object>(String name) => switch (data[name]) {
        final T value => value,
        _ => null,
      };
      return SavedLink(
        address: address,
        site: site,
        headers: headers,
        provider: maybe('provider'),
        source: maybe('source'),
        height: maybe('height'),
        bytes: maybe('bytes'),
        group: maybe('group'),
        subtitles: [
          for (final json in maybe<List<Object?>>('subtitles') ?? const [])
            ?WantedSubtitle.fromJson(json),
        ],
        isJustChosen: data['chosen'] == true,
        isStream: data['stream'] == true,
        knowsTracks: data['tracks'] == true,
        rules: _plain(data['rules'], SiteRules.fromPlain),
        wish: _plain(data['wish'], StreamWish.fromPlain) ?? const StreamWish(),
        madeFrom: _madeFromIn(data['made']),
      );
    }
    return null;
  }

  /// The real address, never one of our own proxy's.
  final Uri address;

  /// What counts as the same site.
  final String site;

  /// What the site is asked with, without the cookies of its bot check.
  final Map<String, String> headers;

  /// Where the link came from, as its page named it. A new one for the same
  /// film is found by it.
  final String? provider;
  final String? source;
  final int? height;
  final int? bytes;
  final String? group;

  /// The subtitles that aren't there yet.
  final List<WantedSubtitle> subtitles;

  /// Whether the person has chosen this link for a download that had another
  /// one, and nothing has come from it yet. It may then bring another film.
  final bool isJustChosen;

  /// Whether the site has a list there, whose parts make the film. The size in
  /// the row is a guess then, and never handed over as a fact. It stays so: a
  /// film in the list's place is as good as a refusal.
  final bool isStream;

  /// Whether the subtitles that a stream's list names are among the [subtitles],
  /// or were.
  final bool knowsTracks;

  /// Whether the lists have to be read for [subtitles].
  bool get needsLists =>
      isStream && (!knowsTracks || subtitles.any((it) => it.isList));

  /// What the extension has said of the addresses in such a list, or null.
  final SiteRules? rules;

  /// Which of its sizes and languages to save. It is kept from the start on, so
  /// that the download goes on with the same one wherever it does.
  final StreamWish wish;

  /// What to choose of another link in the place of this one, or null when nobody
  /// has chosen yet, as for one of v2's. It may have as much as there is [room]
  /// for by now, with what is there of it.
  ///
  /// A stream with a part ([hasPart]) goes on with the same picture, for of
  /// another one the part would be worth nothing: unless a film of its [size]
  /// has no room any more.
  StreamWish? wishFor({required bool hasPart, int? room, int? size}) {
    if (!isStream && wish == const StreamWish()) return null;
    final hasRoom = room == null || size == null || size <= room;
    return isStream && hasPart && hasRoom ? wish : wish.within(room);
  }

  /// What debrid made this link from ([StreamResult.madeFrom]), or null for any
  /// other link.
  ///
  /// **A row of a download is the one place where it is kept** (plan 5D, 5D-9):
  /// such a link runs out while a film waits for its turn, and debrid alone has
  /// the same file again. It goes with the link, as soon as the film is there.
  /// It is never logged or shown: a magnet says what somebody watches.
  final ({String magnet, String? filename})? madeFrom;

  /// What stays when the film is there: what the missing [subtitles] need, and
  /// nothing without one. That is all of it for a stream's own. For others only
  /// the site is left of the address, by which they are asked for or not.
  SavedLink? get left => needsLists
      ? this
      : subtitles.isEmpty
      ? null
      : SavedLink(
          address: Uri(
            scheme: address.scheme,
            host: address.host,
            port: address.hasPort ? address.port : null,
          ),
          site: site,
          headers: headers,
          subtitles: subtitles,
        );

  /// The same link with other [subtitles] missing, no longer just chosen, or
  /// known to be a stream, or what its list names, or with another [wish].
  SavedLink copyWith({
    List<WantedSubtitle>? subtitles,
    bool? isJustChosen,
    bool? isStream,
    bool? knowsTracks,
    StreamWish? wish,
  }) => SavedLink(
    address: address,
    site: site,
    headers: headers,
    provider: provider,
    source: source,
    height: height,
    bytes: bytes,
    group: group,
    subtitles: subtitles ?? this.subtitles,
    isJustChosen: isJustChosen ?? this.isJustChosen,
    isStream: isStream ?? this.isStream,
    knowsTracks: knowsTracks ?? this.knowsTracks,
    rules: rules,
    wish: wish ?? this.wish,
    madeFrom: madeFrom,
  );

  /// What the row keeps.
  DownloadLink toLink() => DownloadLink({
    'address': '$address',
    'site': site,
    if (headers.isNotEmpty) 'headers': headers,
    'provider': ?provider,
    'source': ?source,
    'height': ?height,
    'bytes': ?bytes,
    'group': ?group,
    if (subtitles.isNotEmpty)
      'subtitles': [for (final subtitle in subtitles) subtitle.toJson()],
    if (isJustChosen) 'chosen': true,
    if (isStream) 'stream': true,
    if (knowsTracks) 'tracks': true,
    'rules': ?rules?.toPlain(),
    if (wish != const StreamWish()) 'wish': wish.toPlain(),
    if (madeFrom case (:final magnet, :final filename))
      'made': {'magnet': magnet, 'filename': ?filename},
  });

  @override
  bool operator ==(Object other) =>
      other is SavedLink && other.toLink() == toLink();

  @override
  int get hashCode => toLink().hashCode;

  /// Says that there is a link, and nothing of it.
  @override
  String toString() => 'SavedLink(hidden)';
}

/// What the link of a download is to be like that has none yet: the one that the
/// person picked for the first of several episodes. It stands in the row until
/// a link takes its place, and holds no address.
@immutable
final class LinkPattern {
  const LinkPattern({
    this.provider,
    this.source,
    this.height,
    this.group,
    this.isDebrid = false,
    this.languages = const {},
  });

  LinkPattern.of(StreamResult link)
    : provider = _said(link.providerName),
      source = _said(link.source),
      height = link.quality,
      group = link.bingeGroup,
      isDebrid = link.madeFrom != null || isTorrentLink(link),
      languages = languagesOf(link);

  /// What a new link in the place of [link] is to be like.
  LinkPattern.ofSaved(SavedLink link)
    : provider = link.provider,
      source = link.source,
      height = link.height,
      group = link.group,
      isDebrid = link.madeFrom != null,
      languages = const {};

  /// The pattern in [link], a row's, or null when it has none.
  static LinkPattern? read(DownloadLink? link) {
    if (link == null || link.holdsV2Task) return null;
    if (link.data['like'] case final Map<String, Object?> like) {
      T? maybe<T extends Object>(String name) => switch (like[name]) {
        final T value => value,
        _ => null,
      };
      return LinkPattern(
        provider: maybe('provider'),
        source: maybe('source'),
        height: maybe('height'),
        group: maybe('group'),
        isDebrid: like['debrid'] == true,
        languages: {
          for (final it in maybe<List<Object?>>('speaks') ?? const [])
            if (it is String) it,
        },
      );
    }
    return null;
  }

  /// Where it came from, as its page named it.
  final String? provider;

  /// Its label, which can say how high it is.
  final String? source;
  final int? height;

  /// The add-on's own sign for "the same release" ([StreamResult.bingeGroup]).
  final String? group;

  /// Whether the person's debrid service had made it from a torrent, or fetches
  /// that torrent now. Only then may a torrent be sent there for this download
  /// too.
  final bool isDebrid;

  /// The languages that its release names, for one of debrid's ([languagesOf]).
  final Set<String> languages;

  /// What the row keeps.
  DownloadLink toLink() => DownloadLink({
    'like': {
      'provider': ?provider,
      'source': ?source,
      'height': ?height,
      'group': ?group,
      if (isDebrid) 'debrid': true,
      if (languages.isNotEmpty) 'speaks': [...languages],
    },
  });

  /// As a link that was playing, for whoever sorts others by it. It leads
  /// nowhere.
  StreamResult toStream() => StreamResult(
    url: '',
    source: source ?? '',
    providerName: provider ?? 'Unknown',
    quality: height,
    bingeGroup: group,
  );

  @override
  bool operator ==(Object other) =>
      other is LinkPattern &&
      other.provider == provider &&
      other.source == source &&
      other.height == height &&
      other.group == group &&
      other.isDebrid == isDebrid &&
      setEquals(other.languages, languages);

  @override
  int get hashCode => Object.hash(
    provider,
    source,
    height,
    group,
    isDebrid,
    Object.hashAllUnordered(languages),
  );

  /// Says that there is a pattern, and nothing of it.
  @override
  String toString() => 'LinkPattern(hidden)';
}

/// The person's debrid service has to fetch the file of a download first. It
/// stands in the row beside the link that is dead, or the wish for one, and goes
/// with it.
@immutable
final class DebridFetch {
  const DebridFetch({
    required this.sinceMs,
    this.torrent,
    this._addonRef,
    this.isChosen = false,
  });

  /// The one in [link], a row's, or null when nothing is fetched for it.
  static DebridFetch? read(DownloadLink? link) {
    if (link == null || link.holdsV2Task) return null;
    if (link.data['fetched']
        case {'since': final int since} && final Map<String, Object?> data) {
      T? maybe<T extends Object>(String name) => switch (data[name]) {
        final T value => value,
        _ => null,
      };
      final magnet = maybe<String>('magnet');
      return DebridFetch(
        sinceMs: since,
        torrent: magnet == null
            ? null
            : StreamResult(
                url: magnet,
                source: maybe('source') ?? '',
                providerName: maybe('provider') ?? 'Unknown',
                quality: maybe('height'),
                bingeGroup: maybe('group'),
              ),
        addonRef: maybe('addon'),
        isChosen: data['chosen'] == true,
      );
    }
    return null;
  }

  /// When debrid said so first, in milliseconds since the epoch.
  final int sinceMs;

  /// The torrent that it fetches, as its add-on has named it. Null when it is the
  /// one that the dead link was made from.
  ///
  /// What [SavedLink.madeFrom] says of a magnet goes for this one too.
  final StreamResult? torrent;

  /// Whether the person has picked [torrent]. One that the app has found itself
  /// may be another after a Retry; this one stays.
  final bool isChosen;

  /// This one with a new day, or null when what is fetched is to be found anew.
  DebridFetch? begunAnew({required int sinceMs}) => isChosen
      ? DebridFetch(
          sinceMs: sinceMs,
          torrent: torrent,
          addonRef: addonRef,
          isChosen: true,
        )
      : null;

  final String? _addonRef;

  /// The add-on that has [torrent], by its ref: its address, which can hold the
  /// person's key, isn't written down. So a [torrent] that was read names none.
  String? get addonRef => switch (torrent?.finder) {
    final by? when by.system == ExtensionSystem.stremio => stremioAddonRef(by),
    _ => _addonRef,
  };

  /// [link] with [wait] beside it, or without any.
  static DownloadLink on(DownloadLink link, DebridFetch? wait) => DownloadLink(
    {...link.data}
      ..remove('fetched')
      ..addAll({'fetched': ?wait?._toJson()}),
  );

  Map<String, Object?> _toJson() => {
    'since': sinceMs,
    if (torrent case final torrent?) ...{
      'magnet': torrent.url,
      'source': ?_said(torrent.source),
      'provider': ?_said(torrent.providerName),
      'height': ?torrent.quality,
      'group': ?torrent.bingeGroup,
      'addon': ?addonRef,
      if (isChosen) 'chosen': true,
    },
  };

  /// Says that something is fetched, and nothing of it.
  @override
  String toString() => 'DebridFetch(hidden)';
}

/// What [read] makes of [plain], or null when there is nothing or it is damaged.
T? _plain<T extends Object>(Object? plain, T Function(Object? plain) read) {
  if (plain == null) return null;
  try {
    return read(plain);
  } on NotReadable {
    return null;
  }
}

String? _said(String text) => text.trim().isEmpty ? null : text;

/// What debrid made a link from, in [json], or null when it is damaged: then the
/// link counts as any other.
({String magnet, String? filename})? _madeFromIn(Object? json) =>
    switch (json) {
      {'magnet': final String magnet} when magnet.trim().isNotEmpty => (
        magnet: magnet,
        filename: switch (json['filename']) {
          final String name => name,
          _ => null,
        },
      ),
      _ => null,
    };

/// The headers in [json]: none for null, and null when they are damaged.
Map<String, String>? _headersIn(Object? json) => switch (json) {
  null => const {},
  final Map<String, Object?> headers
      when headers.values.every((value) => value is String) =>
    headers.cast<String, String>(),
  _ => null,
};

/// [headers] with what our own proxy adds to them. Without that a site refuses a
/// film that plays: the [referer], where they name none but the proxy itself,
/// and the cookie by which some sites give the picture in HD ([isHd]).
Map<String, String> _asOurProxy(
  Map<String, String> headers, {
  required String? referer,
  required bool isHd,
}) {
  const hd = 'hd=on';
  final sent = {...headers};
  bool names(String name, String key) => key.trim().toLowerCase() == name;
  if (referer != null && !_hasReferer(headers)) {
    sent
      ..removeWhere((key, _) => names('referer', key))
      ..['Referer'] = referer;
  }
  if (isHd) {
    final cookies = [
      for (final MapEntry(:key, :value) in headers.entries)
        if (names('cookie', key)) value,
    ].join('; ');
    if (!cookies.contains(hd)) {
      sent
        ..removeWhere((key, _) => names('cookie', key))
        ..['Cookie'] = cookies.isEmpty ? hd : '$cookies; $hd';
    }
  }
  return sent;
}

/// Whether [headers] name a `Referer` that isn't our own proxy.
bool _hasReferer(Map<String, String> headers) => headers.entries.any(
  (it) =>
      it.key.trim().toLowerCase() == 'referer' &&
      !it.value.contains('127.0.0.1'),
);

/// [headers] without the cookies called [names], and without a Cookie header
/// that has none left.
Map<String, String> _withoutCookies(
  Map<String, String> headers,
  Set<String> names,
) {
  if (names.isEmpty) return headers;
  return {
    for (final MapEntry(key: name, :value) in headers.entries)
      if (name.toLowerCase() != 'cookie')
        name: value
      else if ([
            for (final pair in value.split(';'))
              if (pair.trim().isNotEmpty &&
                  !names.contains(pair.split('=').first.trim()))
                pair.trim(),
          ]
          case final kept when kept.isNotEmpty)
        name: kept.join('; '),
  };
}
