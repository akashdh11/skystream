/// Turning a `PlayerLaunch` into something an engine can actually open.
///
/// `PlayerLaunch.videoUrl` is not a URL. It is an opaque token handed to
/// the active plugin's `loadStreams()`, and plugins are free to put anything
/// in it — an episode page, a `tmdb:` id, or a JSON array of candidate
/// sources — so it must never be handed to `Uri.parse`.
///
/// Resolution is engine-agnostic: it ends at a [StreamResult] and nothing here
/// knows which engine opens it.
library;

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io' show Platform;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderListenable;
import 'package:http/http.dart' as http;
import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StreamQualityTier,
        StreamResult,
        closestFirst,
        kTmdbItemSource;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, rankStremioStreams;
import 'package:sky_net/sky_net.dart';

import '../../../common/device/screen_quality.dart';
import '../../../common/extensions/failure_reason.dart'
    show ExtensionProblem, extensionProblemOf;
import '../../../common/extensions/stremio_play.dart'
    show debridLinkAgain, viaDebrid;
import '../../../common/metadata/title_ids.dart' show sentImdbIdOf;
import '../../../common/l10n/extension_failure_text.dart'
    show extensionProblemText;
import '../../../common/sources/episode_links.dart';
import '../data/known_servers.dart';
import '../data/proxy/cookie_jar.dart' show holdsCheckCookie;
import '../data/proxy/server_habit.dart'
    show agentAt, habitAgainst, otherAgentThan;
import '../data/registry/addon_own_links.dart';
import '../data/registry/addon_playback_launcher.dart';
import '../data/registry/addon_repository.dart';
import '../data/registry/addon_stream_service.dart';
import '../data/registry/addon_stream_source.dart';
import '../data/registry/addon_manifest.dart';
import '../data/registry/addon_meta.dart' show kAddonItemSource;
import '../data/registry/base_provider.dart';
import '../data/registry/extension_manager.dart';
import '../data/torrent_service_provider.dart';
import '../../../core/storage/history_repository.dart';
import '../../../core/network/clearance/clearance.dart';
import '../../../core/services/local_proxy_service.dart';
import '../../../core/services/torrent_service.dart' show ChooseTorrentVideo;
import '../../../core/utils/app_utils.dart';
import '../../../core/utils/stream_quality_sorter.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../library/library.dart' show watchHistoryProvider;
import 'playback_source_mapping.dart' show addressOf;
import 'source_check.dart';
import 'source_client.dart';
import 'written_uri.dart' show parseAsWritten, resolveAsWritten;
import '../../settings/settings.dart'
    show PlayerSettings, QualityPreference, playerSettingsProvider;

/// Just enough of Riverpod to read providers. Both `Ref.read` and
/// `WidgetRef.read` satisfy this, so the resolver can be called from a
/// Notifier or straight from a widget without caring which it got.
typedef ProviderReader = T Function<T>(ProviderListenable<T> provider);

/// A resolved, ordered candidate list plus the one to open first.
class ResolvedPlayback {
  const ResolvedPlayback({
    required this.streams,
    required this.index,
    this.qualityFilteredFallback = false,
    this.askedAhead,
  });

  /// Quality-filtered and sorted, best first. Never empty.
  final List<StreamResult> streams;

  /// Index into [streams] of the stream to play. Later indices are the
  /// failover order.
  final int index;

  /// The quality filter matched nothing and was dropped, so [streams] is
  /// unfiltered. Callers may want to say so.
  final bool qualityFilteredFallback;

  /// When the links were asked for, where that was ahead of time ([askAhead]).
  final DateTime? askedAhead;

  StreamResult get selected => streams[index];
}

/// The links of an episode that were asked for while the one before it still
/// played ([askAhead]).
///
/// They are kept as they were given. [resolvePlayback] puts them in order once
/// the episode plays, by the link, the network and the settings of that moment.
final class LinksAhead {
  LinksAhead._({
    required this.videoUrl,
    required this.askedAt,
    this._streams,
    this._addonLinks,
    this._closestTo,
  });

  /// The episode they are for, as [resolvePlayback] knows it.
  final String videoUrl;

  /// When they were asked for: a link can be good for a while only.
  final DateTime askedAt;

  /// What a provider gave, or was found for a TMDB title.
  final List<StreamResult>? _streams;

  /// What an add-on gave. The one that is to open goes through debrid then.
  final List<AddonStreamSource>? _addonLinks;

  /// Of what was found for a TMDB title: the link it was found by. For another
  /// one, others could have been found.
  final StreamResult? _closestTo;

  /// What a check has found out, by the link's address.
  final Map<String, ProbeOutcome> _checked = <String, ProbeOutcome>{};

  /// What was found for a TMDB title, if it was found by [playing].
  List<StreamResult>? _foundBy(StreamResult? playing) =>
      _closestTo?.url == playing?.url && _closestTo?.quality == playing?.quality
      ? _streams
      : null;

  /// The first of [streams] that plays, from [start] on and round. Null when
  /// that takes another check: nobody has looked at one of them, or none is
  /// good.
  int? _firstGood(List<StreamResult> streams, int start) {
    for (var i = 0; i < streams.length; i++) {
      final row = (start + i) % streams.length;
      final outcome = _checked[streams[row].url];
      if (outcome == null) return null;
      if (outcome.reached) return row;
    }
    return null;
  }
}

/// The identity a stream must present on the network.
///
/// Shared so that every request about one stream looks like the same client.
/// A CDN that ties a signed URL to the requesting agent will 403 if the probe,
/// the licence fetch and the engine disagree — and a media player's own default
/// User-Agent is rejected outright by many of them.
///
/// A stream on a site holding a bot-check clearance carries it: the site's
/// cookies, and the agent they hold under unless the plugin set its own.
Map<String, String> playbackHeaders(StreamResult stream) {
  var headers = <String, String>{...?stream.headers};
  final uri = Uri.tryParse(stream.url);
  if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
    headers = Clearance.instance.withClearance(uri, headers);
  }
  final hasUserAgent = headers.keys.any((k) => k.toLowerCase() == 'user-agent');
  if (!hasUserAgent) headers['User-Agent'] = kDefaultBrowserUserAgent;
  return headers;
}

/// The headers for a file beside [stream]'s video: its subtitles at [to] or,
/// with [signIn], its licence there.
///
/// They are the video's ([playbackHeaders]), but for what signs in. A clearance
/// is [to]'s own, and brings the User-Agent it was earned with: it holds under
/// no other. What the extension set to sign in ([_signsIn]) stays on the
/// video's site, and off a connection less safe than the video's, as in a
/// browser. A licence server gets it wherever it is: an extension has no other
/// way to hand it a token.
///
/// One of the app's own proxies counts as the address it stands for, since it
/// passes the headers on.
Map<String, String> headersBeside(
  StreamResult stream,
  Uri to, {
  bool signIn = false,
}) {
  Uri real(Uri uri) => LocalProxyService.unwrap(uri)?.url ?? uri;
  final target = real(to);
  final from = real(Uri.tryParse(stream.url.trim()) ?? Uri());
  final goesAlong =
      signIn ||
      (Clearance.instance.sameSite(from, target) &&
          (target.isScheme('https') || from.isScheme('http')));

  final headers = playbackHeaders(stream)
    ..removeWhere((name, _) => _signsIn.hasMatch(name));
  if (goesAlong) {
    // The extension's own, without the clearance of the video's site.
    for (final MapEntry(key: name, :value) in {...?stream.headers}.entries) {
      if (_signsIn.hasMatch(name)) headers[name] = value;
    }
  }
  if (Clearance.instance.forUri(target)?.cookies.isNotEmpty ?? false) {
    headers.removeWhere((name, _) => name.toLowerCase() == 'user-agent');
  }
  return Clearance.instance.withClearance(target, headers);
}

/// The names of the headers that sign in: Cookie, Authorization, and what media
/// servers and other services have in their place, such as `X-Emby-Token`.
final RegExp _signsIn = RegExp(
  r'^cookie$|token|auth|session|secret|password|credential|jwt|api[-_]?key',
  caseSensitive: false,
);

/// Turns a resolved candidate into a URL an engine can actually open.
///
/// Only torrents need work: the torrent service downloads and seeds a
/// `magnet:` link or a `.torrent`, then serves it over loopback HTTP, and the
/// engine plays that. The loopback hop means no headers are involved.
///
/// A path stays one: `addressOf` makes the address, and knows that a name may
/// hold `#`, `?` or `%`.
///
/// Of several videos in a torrent [choose] says which.
///
/// Returns null when the torrent could not be prepared, which the caller
/// should surface rather than pass to the engine.
Future<String?> playableUrlFor({
  required ProviderReader read,
  required StreamResult stream,
  ChooseTorrentVideo? choose,
}) async {
  if (isTorrentSource(stream)) {
    final link = torrentLinkOf(stream.url, windowsPaths: Platform.isWindows);
    return link == null
        ? null
        : read(torrentServiceProvider).getStreamUrl(link, choose: choose);
  }
  return stream.url;
}

/// What the torrent service is asked for [link], a magnet or a `.torrent`, or
/// null when [addressOf] finds no address in it.
///
/// The service opens as a file whatever is no link. On Windows a `.torrent` on
/// another machine would so offer that machine the person's sign-in.
String? torrentLinkOf(String link, {required bool windowsPaths}) {
  if (link.startsWith('magnet:')) return link;
  final address = addressOf(link, windowsPaths: windowsPaths);
  if (address == null) return null;
  // `//host/x.torrent`, a link that lost its scheme, would be a path as well.
  return link.trimLeft().startsWith('//') ? '$address' : link;
}

/// Whether this candidate has to go through the torrent service first.
///
/// The path check is deliberately narrowed by [StreamResult.source]: a bare
/// absolute path is normally a local file, and only a torrent-sourced one is a
/// seeded file the service already knows about.
bool isTorrentSource(StreamResult stream) =>
    stream.url.startsWith('magnet:') ||
    stream.url.endsWith('.torrent') ||
    (stream.url.startsWith('/') && stream.source.contains('Torrent'));

/// A URL that names itself as on-demand. Vetoes [_liveUrlShapes], because those
/// are guesses and this is the source saying what it is: Xtream Codes serves
/// VOD from `/movie/` and `/series/`, and Wowza's on-demand HLS lives under
/// `/vod/` while still being cut into `chunklist_*.m3u8` files.
final RegExp _vodMarkers = RegExp(r'/(vod|movies?|series)/');

/// URL shapes that in practice only IPTV and live packagers produce.
///
/// Deliberately narrower than "ends in .m3u8" — a VOD HLS ladder is also
/// `.m3u8`, and calling those live would kill seeking and resume across a large
/// slice of ordinary content. So: the path segments IPTV portals mount channels
/// under, the two live-edge playlist names (`stream.m3u8` from most origins,
/// `chunklist` from Wowza), and the Xtream Codes query that asks for a channel
/// list rather than a file.
final RegExp _liveUrlShapes = RegExp(
  r'/live/|/iptv/|stream\.m3u8|chunklist|(type|output)=m3u8',
);

/// Whether this source should be treated as live.
///
/// The item's own content type wins, then the URL scheme, then the URL's
/// shape. Torrents and local files are always VOD however they are labelled.
/// Decided from data both engines can see rather than from an engine report,
/// because liveness changes buffering, seeking, progress writing and what
/// end-of-media means.
///
/// The URL-shape pass matters because plugins routinely hand back an IPTV feed
/// typed as `movie`. Without it that stream gets VOD caching instead of
/// `:live-caching`, writes progress against a duration that means nothing, and
/// on a drop takes the end-of-media branch instead of reconnecting.
bool isLiveSource(MultimediaItem item, String url) {
  if (url.isEmpty) return item.contentType == MultimediaContentType.livestream;
  final lower = url.toLowerCase();
  if (lower.startsWith('magnet:') ||
      lower.endsWith('.torrent') ||
      lower.startsWith('/')) {
    return false;
  }
  if (item.contentType == MultimediaContentType.livestream) return true;
  if (lower.startsWith('rtmp://') ||
      lower.startsWith('rtsp://') ||
      lower.startsWith('mms://') ||
      lower.startsWith('udp://') ||
      lower.startsWith('rtp://')) {
    return true;
  }
  if (_vodMarkers.hasMatch(lower)) return false;
  return _liveUrlShapes.hasMatch(lower);
}

/// Whether [item] is a film or a show with an entry in a film database: what
/// `RemoteSource.isKnownFilm` says to the engine.
///
/// That it has seasons and episodes isn't enough. Some extensions list a
/// channel's servers as episodes, and hand over a channel as a film. Nor is an id
/// without a year: the app looks for the ids that a source doesn't send by the
/// title's name, and a channel can be called as a film is.
bool isFilmByEntry(MultimediaItem item) => switch (item.contentType) {
  MultimediaContentType.movie ||
  MultimediaContentType.series ||
  MultimediaContentType.anime =>
    item.year != null &&
            ((item.tmdbId ?? 0) > 0 || sentImdbIdOf(item) != null) ||
        const ['mal', 'anilist'].any(
          (service) => (int.tryParse(item.syncData?[service] ?? '') ?? 0) > 0,
        ),
  MultimediaContentType.livestream || MultimediaContentType.other => false,
};

/// Why resolution gave up, as a code the UI can localize.
///
/// Resolution runs with no BuildContext, so it names the failure and
/// [describeStreamFailure] renders it.
enum StreamResolutionFailure {
  noProvider,
  nothingToPlay,
  loadFailed,
  cancelled,
  noStreams,

  /// An extension's own full-screen screen took the Play and left nothing to
  /// play: the player leaves quietly, with nothing to say.
  extensionScreen,
}

/// Resolution failed in a way worth showing the user.
class StreamResolutionException implements Exception {
  const StreamResolutionException(this.failure, {this.problem, this.detail});

  final StreamResolutionFailure failure;

  /// What kept the extension from answering, for
  /// [StreamResolutionFailure.loadFailed]: what the viewer is told.
  final ExtensionProblem? problem;

  /// The underlying error text, in whatever words its extension has: for
  /// [message] alone, never for the viewer.
  final String? detail;

  /// The developer-facing form, for logs and `toString()`. Derived from
  /// [failure] so a diagnostic can never describe a different failure from the
  /// one the viewer is shown. English on purpose; [describeStreamFailure] is
  /// what the viewer sees.
  String get message => switch (failure) {
    StreamResolutionFailure.noProvider => 'No provider selected.',
    StreamResolutionFailure.nothingToPlay => 'Nothing to play.',
    StreamResolutionFailure.loadFailed => 'Could not load sources: $detail',
    StreamResolutionFailure.cancelled => 'Cancelled.',
    StreamResolutionFailure.noStreams => 'No streams found.',
    StreamResolutionFailure.extensionScreen =>
      'The extension showed its own screen.',
  };

  @override
  String toString() => message;
}

/// The viewer-facing wording for a failed resolution: of an extension that gave
/// no answer the one line that the title page has for it too, never its own
/// error.
String describeStreamFailure(
  AppLocalizations l10n,
  StreamResolutionException failure,
) => switch (failure.failure) {
  StreamResolutionFailure.noProvider => l10n.titleMissing,
  StreamResolutionFailure.nothingToPlay => l10n.playerNothingToPlay,
  StreamResolutionFailure.loadFailed => l10n.playerCouldNotLoadSources(
    extensionProblemText(l10n, failure.problem ?? ExtensionProblem.other),
  ),
  StreamResolutionFailure.cancelled => l10n.playerResolutionCancelled,
  StreamResolutionFailure.noStreams => l10n.playerNoStreamsFound,
  // Never shown: the player leaves.
  StreamResolutionFailure.extensionScreen => l10n.playerNothingToPlay,
};

/// Where one candidate's health probe has got to.
///
/// [trying] is reported when the probe is dispatched rather than when it
/// answers, because the probes run as a parallel race.
enum ProbeOutcome {
  trying,

  /// It answered with something to play, and nothing says it cannot be
  /// sought in.
  healthy,

  /// It answered with something to play, from a server that ignores byte
  /// ranges: it plays, but only from its start, so it cannot be sought in and
  /// a resume starts it over. Google's video-downloads host is one.
  unseekable,

  /// No answer, or a refusal: a slow server, or one that refuses such requests,
  /// gives none either.
  unhealthy,

  /// Its server says that there is nothing at this address, or nothing any more.
  gone,

  /// It answered with a web page - a link generator, a login, a missing-file
  /// page served with a 200 - rather than anything to play.
  notVideo,
}

extension ProbeOutcomeReach on ProbeOutcome {
  /// Whether the check got an answer a player can open, seekable or not.
  bool get reached =>
      this == ProbeOutcome.healthy || this == ProbeOutcome.unseekable;
}

/// Resolves [videoUrl] for [item] into playable streams.
///
/// Cancelling [scope] ends it, however far it has come, with
/// [StreamResolutionFailure.cancelled]: Back does so, and a newer resolve.
///
/// [preloadedStreams] short-circuits the plugin call, for callers that have
/// already aggregated sources across plugins. It is taken as given — neither
/// re-sorted, re-filtered nor overridden by watch history — so its first entry
/// is what opens. That holds where [videoUrl] could be opened as it is, too: a
/// saved copy is handed over beside the address its title's history goes by.
///
/// [playing] is the link that was playing before the viewer went on to
/// [episode]. The links closest to it then come first ([closestFirst]), as far
/// as the network of the moment allows ([playingOnThisNetwork]): [playingAsked]
/// is the height the quality setting asked for when it was opened, null for no
/// preference.
///
/// [ahead] is what [askAhead] was given for this very [videoUrl]. Nobody is
/// asked again then, as far as it goes.
///
/// [again] takes no answer that is kept of an add-on: its links have just
/// failed.
///
/// [probeCandidates] is how many candidates are health-checked at once, in
/// priority order, with a dead one's place going to the next in line until a
/// healthy one is known - so a dead link fails over before the engine spins on
/// a connect timeout. Of a list that came ranked, the first is checked alone,
/// and the others only once it has failed. Pass 0 to skip probing.
/// [probeBudget] caps how long that may take before playback starts on the
/// best found so far. A lone candidate, the only one in the list or a link
/// opened on its own, is checked too, for at most [kSingleProbeWait]: its
/// check reads the file's size, which the buffer rule sizes the first open
/// from (spec 1.2).
///
/// [resumes] says whether playback picks up in the middle, by what is known at
/// that moment. The check of a ranked list then passes by a link that plays
/// only from its start while there may be one that can seek.
///
/// [onCandidates] fires as soon as the ordered list exists; indices in every
/// later report and in [ResolvedPlayback] are indices into that list.
/// [onProbe] fires for each candidate as it is dispatched and again as it
/// settles. Neither changes what is resolved.
///
/// Completing [pick] with an index into that list ends the race on exactly
/// that candidate: the viewer chose it from the source list while the check
/// was running, and the probes do not overrule them. Distinct from [scope],
/// which abandons resolution altogether. Completing [abandon] ends a check
/// still running, for a caller that has stopped waiting - the screen closing -
/// so nothing it armed outlives it.
Future<ResolvedPlayback> resolvePlayback({
  required ProviderReader read,
  required MultimediaItem item,
  required String videoUrl,
  required CallScope scope,
  Episode? episode,
  StreamResult? playing,
  int? playingAsked,
  List<StreamResult>? preloadedStreams,
  bool again = false,
  LinksAhead? ahead,
  int probeCandidates = 3,
  Duration probeBudget = kProbeBudget,
  bool Function()? resumes,
  void Function(List<StreamResult> streams)? onCandidates,
  void Function(int index, ProbeOutcome outcome)? onProbe,
  Future<int>? pick,
  Future<void>? abandon,
}) async {
  void endIfCancelled() {
    if (!scope.isCancelled) return;
    throw const StreamResolutionException(StreamResolutionFailure.cancelled);
  }

  final preloaded = preloadedStreams ?? const <StreamResult>[];
  final direct = preloaded.isEmpty ? _directStream(item, videoUrl) : null;
  if (direct != null) {
    final streams = [direct];
    onCandidates?.call(streams);
    // A link to a server is checked as any lone candidate is; a torrent or a
    // file on this device has no size a check could read.
    final scheme = Uri.tryParse(direct.url)?.scheme;
    if (probeCandidates > 1 &&
        !isUncheckableSource(direct) &&
        (scheme == 'http' || scheme == 'https')) {
      await _firstHealthyStream(
        streams,
        startIndex: 0,
        limit: probeCandidates,
        budget: probeBudget,
        scope: scope,
        known: read(knownServersProvider),
        onProbe: onProbe,
        pick: pick,
        abandon: abandon,
      );
      endIfCancelled();
    }
    return ResolvedPlayback(streams: streams, index: 0);
  }

  // A TMDB title's links are found for it, whatever is installed; a Stremio
  // item's come from the add-on it came from (Stremio direct play). For
  // neither is a plugin asked, for an episode after the first too.
  final episodeLinks = preloaded.isEmpty ? _episodeLinksOf(read, item) : null;
  final addon = _addonOf(read, item);
  final provider = _resolveProvider(read, item);
  if (provider == null &&
      addon == null &&
      episodeLinks == null &&
      preloaded.isEmpty) {
    throw const StreamResolutionException(StreamResolutionFailure.noProvider);
  }
  if (videoUrl.isEmpty && preloaded.isEmpty) {
    throw const StreamResolutionException(
      StreamResolutionFailure.nothingToPlay,
    );
  }

  // A list handed in is a choice the viewer already made: the sheets put the
  // tapped source first and have ranked the rest themselves. An add-on's
  // answer comes ranked too, best first, as its Play button would play it, and
  // so does what is found for a TMDB title.
  final handPicked = preloaded.isNotEmpty;
  final ranked = handPicked || addon != null || episodeLinks != null;

  // A list handed in keeps its order: nothing is compared with it.
  final like = playing == null || handPicked
      ? null
      : await _playingHere(read, playing, playingAsked);
  endIfCancelled();

  List<StreamResult> raw;
  var asked = false;
  if (handPicked) {
    raw = preloaded;
  } else if (episodeLinks != null) {
    final found = ahead?._foundBy(like);
    asked = found == null;
    raw =
        found ??
        await episodeLinks.find(
          item,
          episode: episode,
          playing: like,
          scope: scope,
        );
  } else if (addon != null) {
    final given = ahead?._addonLinks;
    asked = given == null;
    // The player is open: someone is waiting, so a check that wants a click
    // may show its sheet.
    final links =
        given ??
        await _askAddon(
          read,
          addon,
          item,
          videoUrl,
          scope,
          personWaiting: true,
          again: again,
        );
    raw = await _addonStreams(
      read,
      links,
      like,
      scope,
      isEpisode: _episodeAt(item, videoUrl) != null,
    );
  } else if (ahead?._streams case final given?) {
    raw = given;
  } else {
    asked = true;
    try {
      raw = await provider!.loadStreams(videoUrl, scope: scope);
    } on ExtensionScreenEnded {
      throw const StreamResolutionException(
        StreamResolutionFailure.extensionScreen,
      );
    } catch (e) {
      endIfCancelled();
      throw StreamResolutionException(
        StreamResolutionFailure.loadFailed,
        problem: extensionProblemOf(e),
        detail: '$e',
      );
    }
  }
  endIfCancelled();
  if (raw.isEmpty) {
    throw const StreamResolutionException(StreamResolutionFailure.noStreams);
  }

  // Ranking that list again opens a source nobody picked, and a filter can
  // drop the picked one out of it altogether.
  var didFallback = false;
  final settings = await _playerSettings(read);
  final streams = ranked
      ? raw
      : closestFirst(
          settings == null
              ? raw
              : await _byQuality(read, raw, settings, (v) => didFallback = v),
          playing: like,
        );
  endIfCancelled();
  if (streams.isEmpty) {
    throw const StreamResolutionException(StreamResolutionFailure.noStreams);
  }
  onCandidates?.call(streams);

  final saved = ranked ? 0 : _savedStreamIndex(read, item, streams);
  final good = asked || ranked ? null : ahead?._firstGood(streams, saved);
  if (good != null) {
    for (final (row, stream) in streams.indexed) {
      final outcome = ahead?._checked[stream.url];
      if (outcome != null) onProbe?.call(row, outcome);
    }
  }
  final index = probeCandidates <= 1
      ? saved
      : good ??
            await _firstHealthyStream(
              streams,
              startIndex: saved,
              limit: probeCandidates,
              budget: probeBudget,
              scope: scope,
              known: read(knownServersProvider),
              ranked: ranked,
              resumes: resumes,
              onProbe: onProbe,
              pick: pick,
              abandon: abandon,
            );
  endIfCancelled();

  return ResolvedPlayback(
    streams: streams,
    index: index,
    qualityFilteredFallback: didFallback,
    askedAhead: asked ? null : ahead?.askedAt,
  );
}

/// How long the check of [askAhead] looks for a link that plays.
const Duration _kAheadProbeBudget = Duration(seconds: 30);

/// Asks for the links of [episode] while the one before it still plays, so that
/// it can start at once. Null when that leads nowhere: whoever plays the
/// episode then asks as ever. It never throws.
///
/// **Nothing shows and nothing starts.** Whoever is asked knows that nobody
/// waits yet, so no check, captcha or dialog comes up over the picture. Debrid
/// isn't asked, nor is a link that came ranked checked: it can be one that
/// makes debrid fetch the film for the person. Those two follow as the episode
/// plays.
///
/// A provider's links are checked here, one after the other, until one is good.
/// [onLinks] hears of them before that, for an episode that starts meanwhile:
/// what is known by then stands in them.
///
/// [videoUrl], [playing] and [playingAsked] are what [resolvePlayback] is going
/// to get.
Future<LinksAhead?> askAhead({
  required ProviderReader read,
  required MultimediaItem item,
  required String videoUrl,
  required Episode episode,
  required CallScope scope,
  StreamResult? playing,
  int? playingAsked,
  void Function(LinksAhead links)? onLinks,
}) async {
  if (videoUrl.isEmpty || _directStream(item, videoUrl) != null) return null;
  final askedAt = clock.now();
  try {
    final like = playing == null
        ? null
        : await _playingHere(read, playing, playingAsked);
    if (scope.isCancelled) return null;

    if (_episodeLinksOf(read, item) case final links?) {
      final found = await links.find(
        item,
        episode: episode,
        playing: like,
        ahead: true,
        scope: scope,
      );
      // A torrent on top may be one that debrid has: only an ask that somebody
      // waits for finds out.
      if (scope.isCancelled || found.isEmpty || isTorrentSource(found.first)) {
        return null;
      }
      return LinksAhead._(
        videoUrl: videoUrl,
        askedAt: askedAt,
        streams: found,
        closestTo: like,
      );
    }

    if (_addonOf(read, item) case final addon?) {
      final links = await _askAddon(
        read,
        addon,
        item,
        videoUrl,
        scope,
        personWaiting: false,
      );
      if (scope.isCancelled || links.isEmpty) return null;
      return LinksAhead._(
        videoUrl: videoUrl,
        askedAt: askedAt,
        addonLinks: links,
      );
    }

    final given = await _resolveProvider(
      read,
      item,
    )?.loadStreamsAhead(videoUrl, scope: scope);
    if (scope.isCancelled || given == null || given.isEmpty) return null;
    final ahead = LinksAhead._(
      videoUrl: videoUrl,
      askedAt: askedAt,
      streams: given,
    );
    onLinks?.call(ahead);
    final settings = await _playerSettings(read);
    final streams = closestFirst(
      settings == null
          ? given
          : await _byQuality(read, given, settings, (_) {}),
      playing: like,
    );
    if (scope.isCancelled) return null;
    final checking = CallScope(parent: scope);
    await _firstHealthyStream(
      streams,
      startIndex: _savedStreamIndex(read, item, streams),
      limit: 1,
      budget: _kAheadProbeBudget,
      scope: checking,
      known: read(knownServersProvider),
      onProbe: (row, outcome) {
        if (outcome == ProbeOutcome.trying) return;
        ahead._checked[streams[row].url] = outcome;
      },
    );
    // With its time up it would go on behind this answer, link after link.
    checking.cancel();
    // Of links that are all dead, whoever plays the episode asks for new ones.
    final dead =
        ahead._checked.length == streams.length &&
        !ahead._checked.values.any((outcome) => outcome.reached);
    return scope.isCancelled || dead ? null : ahead;
  } on Object catch (error) {
    // Nobody waits for it, so nobody is told.
    if (kDebugMode) debugPrint('askAhead: ${error.runtimeType}');
    return null;
  }
}

/// The link of [ahead] that [resolvePlayback] would open, by the network and the
/// settings of this moment. It asks nobody and never throws.
///
/// Null where that takes another check: [askAhead] checks a provider's links
/// alone, and with other settings one can come first that nobody has looked at.
Future<StreamResult?> choiceAhead(
  LinksAhead ahead, {
  required ProviderReader read,
  required MultimediaItem item,
  StreamResult? playing,
  int? playingAsked,
}) async {
  // Before the links are put in order: that asks debrid for an add-on's, and
  // for a TMDB title's it can ask everybody.
  if (!ahead._checked.values.any((outcome) => outcome.reached)) return null;
  try {
    final resolved = await resolvePlayback(
      read: read,
      item: item,
      videoUrl: ahead.videoUrl,
      scope: CallScope(),
      playing: playing,
      playingAsked: playingAsked,
      ahead: ahead,
      // The order, and where in it to begin.
      probeCandidates: 0,
    );
    final good = ahead._firstGood(resolved.streams, resolved.index);
    return good == null ? null : resolved.streams[good];
  } on Object catch (error) {
    if (kDebugMode) debugPrint('choiceAhead: ${error.runtimeType}');
    return null;
  }
}

/// Local files, remote casts and torrents are already playable and never go
/// through a plugin.
StreamResult? _directStream(MultimediaItem item, String videoUrl) {
  final isTorrent =
      item.provider == 'Torrent' ||
      videoUrl.startsWith('magnet:') ||
      videoUrl.endsWith('.torrent');
  final isDirect =
      item.provider == 'Remote' ||
      item.provider == 'Local' ||
      AppUtils.isLocalFile(videoUrl);

  if (!isTorrent && !isDirect) return null;
  return StreamResult(
    url: videoUrl,
    source: isTorrent ? 'Torrent' : 'Video',
    providerName: item.provider ?? 'Local',
    headers: const {},
  );
}

/// Whether the player was opened with a link that the person typed, on the
/// developer page. An extension can call itself `Remote` too, but its titles
/// always bring the [sources] they were opened with.
bool isTypedLink(MultimediaItem item, List<StreamResult>? sources) =>
    item.provider == 'Remote' && sources == null;

/// The plugin [resolvePlayback] would ask for [item]'s streams, or null when
/// it would ask none: a local file, a torrent or a direct link plays as it is,
/// and a TMDB title's links are found for it.
///
/// For saying who is being waited on. Resolution itself does not go through
/// this, but it answers from the same functions, so the two cannot name
/// different plugins.
SkyStreamProvider? pluginFor(
  ProviderReader read,
  MultimediaItem item,
  String videoUrl,
) {
  if (_directStream(item, videoUrl) != null) return null;
  if (_episodeLinksOf(read, item) != null) return null;
  return _resolveProvider(read, item);
}

/// Whom a site's check that the links of [item] may wait for is filed under
/// (`HostCheck.sources`): its plugin, or its add-on. Empty where nobody is
/// asked; null for a TMDB title, for which everybody is.
Set<String>? checkSourcesFor(
  ProviderReader read,
  MultimediaItem item,
  String videoUrl,
) {
  if (_directStream(item, videoUrl) != null) return const {};
  if (_episodeLinksOf(read, item) != null) return null;
  return {
    ?(_addonOf(read, item)?.id.label ??
        _resolveProvider(read, item)?.checkSource),
  };
}

/// Who finds the links of [item] when it is a TMDB title, which has no
/// provider and no add-on of its own to ask; null for any other, and while
/// the app has nobody who can.
EpisodeLinks? _episodeLinksOf(ProviderReader read, MultimediaItem item) =>
    item.source == kTmdbItemSource ? read(episodeLinksProvider) : null;

/// The provider of [item], or the active one when it names none that is there,
/// unless [orActive] is false.
SkyStreamProvider? _resolveProvider(
  ProviderReader read,
  MultimediaItem item, {
  bool orActive = true,
}) {
  // A Stremio item has no plugin behind it, and the active one knows nothing
  // of its ids: asked anyway, it answered with another title's links.
  if (item.source == kAddonItemSource) return null;
  final active = read(activeProviderProvider);
  final wanted = item.provider;
  if (wanted != null) {
    final match = read(extensionManagerProvider.notifier)
        .getAllProviders()
        .firstWhereOrNull((p) => p.packageName == wanted || p.name == wanted);
    if (match != null) return match;
  }
  return orActive ? active : null;
}

/// The install a Stremio item's links come from - the one whose link is
/// playing, else the one that described it - while it is installed and on;
/// null for anything else.
ManagedAddon? _addonOf(ProviderReader read, MultimediaItem item) {
  final url = item.streamAddonUrl ?? item.addonUrl;
  if (item.source != kAddonItemSource || url == null) return null;
  return read(addonRepositoryProvider).enabled
      .firstWhereOrNull((a) => a.manifestUrl == url);
}

/// [videoUrl]'s links from [addon], best first: an episode by its own id and
/// numbers, a movie by the item's, asked as the type the add-on published and
/// the way the page's Play button asks. While [personWaiting], a check that
/// wants a click may show its sheet. [again] takes no kept answer.
Future<List<AddonStreamSource>> _askAddon(
  ProviderReader read,
  ManagedAddon addon,
  MultimediaItem item,
  String videoUrl,
  CallScope scope, {
  required bool personWaiting,
  bool again = false,
}) async {
  // Asked for at once, so that the links don't wait for it.
  final heights = read(heightOrderProvider)();
  final episode = _episodeAt(item, videoUrl);
  final request = AddonStreamRequest(
    type:
        item.addonType ??
        (item.contentType == MultimediaContentType.movie ? 'movie' : 'series'),
    contentId: item.url,
    videoId: episode == null ? null : videoUrl,
    season: episode?.season,
    episode: episode?.episode,
    imdbId: item.imdbId,
    tmdbId: item.tmdbId,
    title: item.title,
    year: item.year,
  );
  final links = await ownPlayableLinks(
    read(addonStreamServiceProvider),
    addon,
    request,
    scope: scope,
    personWaiting: personWaiting,
    again: again,
  );
  return rankStremioStreams(
    links,
    title: item.title,
    year: item.year,
    heights: await heights,
  );
}

/// The episode of [item] that [videoUrl] stands for, or null for a film.
Episode? _episodeAt(MultimediaItem item, String videoUrl) =>
    item.episodes?.firstWhereOrNull((e) => e.url == videoUrl);

/// An add-on's [links], as the player opens them. Those closest to
/// [playing] come before the best ([closestFirst]). The top one goes through
/// debrid when it is a torrent and debrid is set up, which is told whether it
/// [isEpisode]: a pack can hold a film larger than all of its episodes.
Future<List<StreamResult>> _addonStreams(
  ProviderReader read,
  List<AddonStreamSource> links,
  StreamResult? playing,
  CallScope scope, {
  required bool isEpisode,
}) async {
  // Debrid may start a download on the person's account for the link it is
  // asked for. So it is asked for the one that is to open, once that is known,
  // and not for somebody who has left.
  final converter = read(addonStreamConverterProvider);
  final sourceOf = <StreamResult, AddonStreamSource>{
    for (final link in links)
      for (final result in converter.toStreamResults([link])) result: link,
  };
  final ordered = [
    for (final result in closestFirst([...sourceOf.keys], playing: playing))
      sourceOf[result]!,
  ];
  if (ordered.isEmpty || scope.isCancelled) return const <StreamResult>[];
  final top = await viaDebrid(
    read,
    ordered.first,
    scope: scope,
    isEpisode: isEpisode,
  );
  return converter.toStreamResults(ordered, selected: top);
}

/// The links there are now for what plays, asked where the ones the player has
/// came from: [playing], one of those, has run out. Null when there is nobody
/// to ask. What the one who is asked throws comes through.
///
/// Nothing is ranked, checked or sent through debrid here: the player takes
/// the mirrors it has out of the answer, and keeps its own order.
///
/// A link that debrid made is asked for at debrid alone, by what it was made
/// from, and that is the one link of the answer.
///
/// No kept answer counts: it would hold the links that have run out.
///
/// Asked [quietly], nothing comes up for a person while the film still plays: no
/// site's check, no captcha, no dialog and no screen of an extension's own. Then
/// an empty answer says nothing, and null is also for one that can't promise it.
Future<List<StreamResult>?> reloadStreams({
  required ProviderReader read,
  required MultimediaItem item,
  required Episode? episode,
  required String videoUrl,
  required StreamResult playing,
  required bool quietly,
  required CallScope scope,
}) async {
  if (playing.madeFrom case final madeFrom?) {
    final url = await debridLinkAgain(read, madeFrom, scope: scope);
    return url == null ? null : [playing.copyWith(url: url)];
  }
  if (isUncheckableSource(playing) || _directStream(item, videoUrl) != null) {
    return null;
  }
  if (_episodeLinksOf(read, item) case final links?) {
    return links.find(
      item,
      episode: episode,
      playing: playing,
      ahead: quietly,
      again: true,
      scope: scope,
    );
  }
  // A list can hold the links of several add-ons: the one that found this link
  // is asked, not the one the title was opened from.
  final finder = playing.finder;
  final addon = item.source == kAddonItemSource && finder != null
      ? read(addonRepositoryProvider).enabled
            .firstWhereOrNull((a) => a.id == finder)
      : _addonOf(read, item);
  if (addon != null) {
    final links = await _askAddon(
      read,
      addon,
      item,
      videoUrl,
      scope,
      personWaiting: !quietly,
      again: true,
    );
    return read(addonStreamConverterProvider).toStreamResults(links);
  }
  if (videoUrl.isEmpty) return null;
  final provider = _resolveProvider(
    read,
    item,
    orActive: item.provider == null,
  );
  return quietly
      ? provider?.loadStreamsAhead(videoUrl, scope: scope)
      : provider?.loadStreams(videoUrl, scope: scope);
}

/// [playing] as another episode's links are compared with it on the network the
/// device is on now.
Future<StreamResult> _playingHere(
  ProviderReader read,
  StreamResult playing,
  int? askedThen,
) async {
  final settings = await _playerSettings(read);
  if (settings == null) return playing;
  final metered = await isOnMeteredNetwork();
  final preference = metered ? settings.mobileQuality : settings.wifiQuality;
  return playingOnThisNetwork(
    playing,
    askedThen: askedThen,
    askedNow: qualityPreferenceHeight(preference),
    metered: metered,
    covering: (await _deviceQuality(read, preference))?.covering,
  );
}

/// What suits this device, where [preference] goes by it.
Future<DeviceQuality?> _deviceQuality(
  ProviderReader read,
  QualityPreference preference,
) async => preference == QualityPreference.automatic
    ? await read(deviceQualityProvider)()
    : null;

/// Settings can still be loading when playback starts. Silently skipping the
/// quality preference for that window would make the chosen source depend on
/// how warm the cache was, so wait for it instead.
Future<PlayerSettings?> _playerSettings(ProviderReader read) async {
  final snapshot = read(playerSettingsProvider);
  final data = snapshot.asData;
  if (data != null) return data.value;
  try {
    return await read(playerSettingsProvider.future);
  } catch (_) {
    return null;
  }
}

/// Metered link → mobileQuality, unmetered → wifiQuality. If the filter leaves
/// nothing it is dropped rather than failing playback, and [onFallback] reports
/// that.
///
/// Asked once, when playback is resolved, and deliberately not re-asked on a
/// handover: the candidate order is also what failover walks, and the walk
/// records which indices it has tried, so re-sorting mid-session would make
/// that record point at different sources. A viewer who leaves Wi-Fi keeps the
/// rendition they are watching until something else reopens the media, which
/// is the same answer every other player gives.
Future<List<StreamResult>> _byQuality(
  ProviderReader read,
  List<StreamResult> streams,
  PlayerSettings settings,
  void Function(bool) onFallback,
) async {
  final preference = await qualityPreferenceInForce(settings);
  final filtered = filterStreamsByQuality(
    streams,
    preference,
    settings.qualityFilterMode,
    onFallback: onFallback,
  );
  final device = await _deviceQuality(read, preference);
  return sortStreamsByQuality(
    filtered,
    preference,
    covering: device?.covering ?? StreamQualityTier.q1080,
    highest: device?.highest,
  );
}

/// The source the user last watched this title on, so switching episodes keeps
/// the working provider instead of re-picking from scratch.
int _savedStreamIndex(
  ProviderReader read,
  MultimediaItem item,
  List<StreamResult> streams,
) {
  try {
    final lastUrl =
        read(historyRepositoryProvider).getLastStreamUrl(item.url) ??
        read(watchHistoryProvider)
            .firstWhereOrNull((h) => h.item.url == item.url)
            ?.lastStreamUrl;

    if (lastUrl != null) {
      final found = streams.indexWhere((s) => s.url == lastUrl);
      if (found != -1) return found;
    }
  } catch (e) {
    if (kDebugMode) debugPrint('resolvePlayback: saved stream lookup: $e');
  }
  return 0;
}

/// How long the rolling check may run before playback starts regardless: on
/// the best candidate it has found, or the first it has not found dead when it
/// has found none. Fifty dead links at up to six seconds a batch is minutes of
/// spinner.
const Duration kProbeBudget = Duration(seconds: 10);

/// The longest a lone candidate's check holds its first open: long enough for
/// a server's answer, which carries the file's size the buffer rule sizes
/// from (spec 1.2). A list of several is checked first already.
const Duration kSingleProbeWait = Duration(seconds: 1);

/// Checks candidates in priority order, [limit] at a time, and resolves as
/// soon as the highest-priority healthy one is known - with [0,1,2], a
/// healthy 0 returns immediately rather than waiting on 1 and 2.
///
/// Rolling: a candidate found dead hands its place to the next unchecked one
/// in line, so the check keeps [limit] going until something answers - and
/// carries on doing so after it has answered, in the background, for the ones
/// still out: the source list shows every slot filled rather than a dead one
/// left where it fell. It used to look at the top three and stop, which left
/// a dead one among them unreplaced and, with all three dead, opened the
/// first of them anyway. Completing the caller's `abandon`, or cancelling
/// [scope], stops it.
///
/// Of a [ranked] list the first is somebody's choice, and it is checked alone:
/// only once it has failed are the others asked, [limit] at a time as above,
/// and none after the choice is made. Asking a debrid link can start a
/// download on the person's account.
///
/// Where playback of a [ranked] list [resumes] in the middle, a link that
/// plays only from its start would lose the viewer's place. The check goes on
/// as if it had failed, and comes back to it when none it asked can seek.
///
/// Falls back to [startIndex] if every candidate fails, so a wrong probe never
/// blocks playback outright, and to the best found so far once [budget] runs
/// out: a good one, else the first that is not known to be dead.
///
/// A lone candidate is checked the same way, for at most [kSingleProbeWait]:
/// there is nothing to choose, but the check reads the file's size.
Future<int> _firstHealthyStream(
  List<StreamResult> streams, {
  required int startIndex,
  required int limit,
  required Duration budget,
  required CallScope scope,
  required KnownServers known,
  bool ranked = false,
  bool Function()? resumes,
  void Function(int index, ProbeOutcome outcome)? onProbe,
  Future<int>? pick,
  Future<void>? abandon,
}) async {
  if (streams.isEmpty) return 0;
  final start = startIndex.clamp(0, streams.length - 1);

  // Every candidate, in priority order: the preferred one, then the rest of
  // the ring after it.
  final order = <int>[
    for (var i = 0; i < streams.length; i++) (start + i) % streams.length,
  ];
  final completer = Completer<int>();
  final results = <int, ProbeOutcome>{};
  var dispatched = 0;
  var abandoned = false;
  // Whether only the first is asked: until it has failed.
  var alone = ranked;
  bool resuming() => ranked && (resumes?.call() ?? false);
  Timer? deadline;

  /// Ends the check on [index]. The deadline goes in the same breath, not
  /// after the caller wakes: a probe answering as the screen closes would
  /// otherwise leave it armed for up to [budget] behind a dead screen.
  void finish(int index) {
    if (completer.isCompleted) return;
    deadline?.cancel();
    completer.complete(index);
  }

  /// The best answer the check has actually produced: the highest-priority
  /// candidate that plays from where the viewer was, else one that plays from
  /// its start. With neither, the first that is not known to be dead.
  int bestSoFar() =>
      order.firstWhereOrNull(
        (c) =>
            results[c] == ProbeOutcome.healthy ||
            (results[c] == ProbeOutcome.unseekable && !resuming()),
      ) ??
      order.firstWhereOrNull((c) => results[c] == ProbeOutcome.unseekable) ??
      order.firstWhereOrNull((c) => results[c] == null) ??
      start;

  late final void Function(int count) dispatch;

  void decide() {
    if (completer.isCompleted) return;
    int? fromItsStart;
    // Dispatch follows priority, so nothing undispatched can outrank what is.
    for (final c in order.take(dispatched)) {
      final answer = results[c];
      if (answer == null) return; // a better one is still in flight
      if (!answer.reached) continue;
      if (answer == ProbeOutcome.unseekable && resuming()) {
        fromItsStart ??= c;
        continue;
      }
      finish(c);
      return;
    }
    if (alone) {
      alone = false;
      dispatch(limit);
      if (dispatched > 1) return; // it is the others' turn
    }
    finish(fromItsStart ?? start); // none of them will do
  }

  void record(int idx, ProbeOutcome outcome) {
    // Reported before the completion guard, so a candidate that answers after
    // the check is over still explains itself rather than staying "trying"
    // on screen forever.
    onProbe?.call(idx, outcome);
    results[idx] = outcome;
    // Also once decided: the replacement is for the list, not the choice. A
    // ranked list has its choice only.
    if (!outcome.reached &&
        !abandoned &&
        !alone &&
        !(ranked && completer.isCompleted)) {
      dispatch(1);
    }
    decide();
  }

  dispatch = (count) {
    for (var i = 0; i < count && dispatched < order.length; i++) {
      final idx = order[dispatched++];
      onProbe?.call(idx, ProbeOutcome.trying);
      unawaited(
        probeSource(streams[idx], known: known)
            .then((outcome) => record(idx, outcome))
            .catchError((_) => record(idx, ProbeOutcome.unhealthy)),
      );
    }
  };

  // Armed before the probes are dispatched: a pick that has already happened
  // must win the race rather than lose it by a microtask.
  if (pick != null) {
    unawaited(
      pick.then((index) {
        if (index < 0 || index >= streams.length) return;
        finish(index);
      }),
    );
  }

  for (final end in [scope.whenCancelled, ?abandon]) {
    unawaited(
      end.then((_) {
        abandoned = true;
        finish(start);
      }),
    );
  }

  // A lone candidate is waited for as the race waits for its best one, for a
  // moment at most: there is nothing else to open.
  final wait = order.length > 1 || budget < kSingleProbeWait
      ? budget
      : kSingleProbeWait;
  deadline = Timer(wait, () => finish(bestSoFar()));

  dispatch(alone ? 1 : limit);

  return completer.future;
}

/// Whether the health probe has no way to look at this candidate, and so
/// passes it without asking: a torrent is served by the local engine once it
/// is seeded, and a file on this device answers no request.
///
/// A pass from the probe on one of these therefore says nothing, which the
/// source list has to know before it calls one reachable.
bool isUncheckableSource(StreamResult stream) =>
    stream.url.startsWith('magnet:') ||
    stream.url.endsWith('.torrent') ||
    isFilePath(stream.url) ||
    _servedByTorrServer(stream.url);

/// Whether [url] is a file's path and no link: of one on this device, or of one on
/// another machine, as Windows has it (`\\machine\share\film.mkv`). What may be
/// opened there is for [addressOf] to say.
bool isFilePath(String url) =>
    AppUtils.isLocalFile(url) || url.startsWith(r'\\');

/// A file the app's torrent server serves from a torrent it holds - a pack
/// file the viewer picked. Its loopback address answers only while that
/// torrent is loaded, so a check says nothing about the swarm.
bool _servedByTorrServer(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.host == '127.0.0.1' &&
      uri.path == '/stream' &&
      uri.queryParameters.containsKey('link');
}

/// The health probe for one source, outside the race: the same ranged GET and
/// HEAD, for a source opened without having been checked - picked by the
/// viewer from past the top few, or reached by failover.
Future<bool> isReachable(StreamResult stream) async =>
    (await probeSource(stream)).reached;

/// What the health probe finds out about one source, outside the race.
Future<ProbeOutcome> probeSource(
  StreamResult stream, {
  KnownServers? known,
}) async =>
    (await checkSource(stream, headAfterError: true, known: known)).outcome;

/// How long a check waits for a server's headers (spec *Error handling*:
/// "checks have the probe's 3 s timeouts").
const Duration kCheckTimeout = Duration(seconds: 3);

/// How long it waits for a part's first bytes, which come with the headers: a
/// server that is slow with them has answered all the same.
const Duration _kFirstBytesWait = Duration(milliseconds: 500);

/// A ranged GET for the first kilobyte, with the source's headers, and what it
/// answered (spec 2: "the check is the player's existing ranged GET, with the
/// source's headers, so it also yields the HTTP status").
///
/// The GET answers all the race asks in one request: whether the link
/// answers, whether its server serves byte ranges - the only way a player can
/// jump into a file over HTTP - and, from the first bytes, whether it is a
/// video at all. A HEAD proves only the first, so it is the fallback rather
/// than the lead: a server that refuses the ranged request but answers a
/// plain one still counts as reachable, with nothing said about seeking
/// ([partsAreUnknown]).
///
/// What recovery needs is the class (see [CheckResult]), and a dead host
/// must cost it no more than one timeout: a network error returns at once
/// with no HEAD - a refused GET means a refused HEAD - and so do the statuses
/// that settle a class. Only another 4xx, a server that may refuse ranged
/// GETs, is put to the HEAD. [headAfterError] keeps the race's HEAD after any
/// failure, which is how it finds slow hosts.
///
/// It asks under the name that the server is [known] to let in, as the proxy
/// does (`OtherAgents`). In the race nothing of the source has played yet, so a
/// refusal there may be for that name: then it asks once more under one of the
/// other kind, in what is left of the GET's [timeout]. If that is let in, and gets
/// no web page, the source is good, and [known] has it from then on.
Future<CheckResult> checkSource(
  StreamResult stream, {
  bool headAfterError = false,
  KnownServers? known,
  Duration timeout = kCheckTimeout,
}) async {
  final watch = clock.stopwatch()..start();
  CheckResult done(
    CheckClass kind,
    ProbeOutcome outcome, {
    int? status,
    NetworkFault? fault,
    Duration? retryAfter,
    bool sentWhole = false,
  }) {
    _faults.remove(stream.url);
    if (fault != null) {
      _faults[stream.url] = fault;
      if (_faults.length > 64) _faults.remove(_faults.keys.first);
    }
    return CheckResult(
      kind: kind,
      outcome: outcome,
      status: status,
      fault: fault,
      retryAfter: retryAfter,
      sentWhole: sentWhole,
      elapsed: watch.elapsed,
    );
  }

  if (isUncheckableSource(stream)) {
    return done(CheckClass.answers, ProbeOutcome.healthy);
  }
  final uri = parseAsWritten(stream.url);
  if (uri == null || !uri.hasScheme) {
    return done(CheckClass.gone, ProbeOutcome.unhealthy);
  }
  final own = playbackHeaders(stream);
  final server = '${uri.host}:${uri.port}';
  // What a site's check gave holds under its own name alone, an extension's
  // interceptor may ask in another way, and the app's proxy does this itself.
  final names =
      uri.host == '127.0.0.1' ||
          stream.interceptorHandle != null ||
          holdsCheckCookie(own) ||
          (Clearance.instance.forUri(uri)?.cookies.isNotEmpty ?? false)
      ? null
      : known;
  final ownAgent = own.entries
      .firstWhere((header) => header.key.toLowerCase() == 'user-agent')
      .value;
  final agent = agentAt(names?.habitOfNames(server), own: ownAgent) ?? ownAgent;
  final headers = _under(agent, own);

  int? status;
  Duration? retryAfter;
  NetworkFault? fault;
  var isSiteCheck = false;
  final client = sourceClient();
  try {
    Future<http.StreamedResponse> ask(Map<String, String> headers) =>
        _sendFollowing(client, 'GET', uri, <String, String>{
          ...headers,
          if (!headers.keys.any((name) => name.toLowerCase() == 'range'))
            'Range': 'bytes=0-${kProbeSniffBytes - 1}',
        }).timeout(timeout - watch.elapsed);
    // Only a page or a playlist is worth reading. Hosts send playlists under any
    // type, and send them whole, as they do a file they serve no parts of: only
    // the first bytes tell the two apart. Of a part the very first ones do, which
    // tell an archive.
    Future<List<int>> headOf(http.StreamedResponse resp) async {
      final type = resp.headers['content-type'];
      final head = <int>[];
      if (mayBeWebPage(type) || resp.statusCode == 200 || !_servesParts(resp)) {
        await _readHead(resp.stream, head)
            .timeout(timeout, onTimeout: () {})
            // What came before it broke off has to do. Without it a page can't
            // be told from a film: that is no answer.
            .catchError((Object _) {}, test: (_) => !mayBeWebPage(type));
      } else {
        await _readHead(
          resp.stream,
          head,
          most: kArchiveSniffBytes,
        ).timeout(_kFirstBytesWait, onTimeout: () {}).catchError((Object _) {});
      }
      return head;
    }

    var resp = await ask(headers);
    List<int>? head;
    if (names != null &&
        headAfterError &&
        const {403, 428}.contains(resp.statusCode)) {
      // This hangs up. A server may count its connections.
      unawaited(resp.stream.listen(null).cancel());
      try {
        final other = await ask(_under(otherAgentThan(agent), own));
        names.triedNames(server);
        if (other.statusCode ~/ 100 == 2) {
          final start = await headOf(other);
          // A server that wants somebody else may send a page.
          if (!isWebPage(other.headers['content-type'], start)) {
            names.keepHabit(server, habitAgainst(agent), isSo: true);
            (resp, head) = (other, start);
          }
        }
      } on Object {
        // No answer is no better than a refusal.
      }
    }
    // Nothing to range over: an empty file, which the old one-byte check
    // passed too.
    if (resp.statusCode == 416) {
      return done(CheckClass.answers, ProbeOutcome.healthy, status: 416);
    }
    if (resp.statusCode < 400) {
      final type = resp.headers['content-type'];
      final sentWhole = resp.statusCode == 200;
      head ??= await headOf(resp);
      // An extension's interceptor may make a film of it.
      if (stream.interceptorHandle == null && isArchive(head)) {
        _archives.add(stream.url);
        if (_archives.length > 64) _archives.remove(_archives.first);
        return done(
          CheckClass.gone,
          ProbeOutcome.notVideo,
          status: resp.statusCode,
        );
      }
      final outcome = _outcomeOf(stream.url, uri, resp, head);
      return done(
        CheckClass.answers,
        // An extension's interceptor may ask for it in another way, and get
        // parts.
        outcome == ProbeOutcome.unseekable && stream.interceptorHandle != null
            ? ProbeOutcome.healthy
            : outcome,
        status: resp.statusCode,
        sentWhole:
            sentWhole &&
            outcome != ProbeOutcome.notVideo &&
            !isPlaylist(uri, type, head),
      );
    }
    status = resp.statusCode;
    retryAfter = retryAfterOf(resp.headers['retry-after'], now: clock.now());
    // Any other class is what it is with a check too.
    isSiteCheck =
        checkClassOfStatus(resp.statusCode) == CheckClass.busy &&
        await _isSiteCheck(resp, timeout);
  } catch (error) {
    fault = networkFaultOf(error);
  } finally {
    // Hangs up whatever of the body was not read.
    client.close();
  }

  // An extension's interceptor has a hand in each request of the player's, and
  // had none in this one. So a refusal says no more than that the server is
  // there.
  if (stream.interceptorHandle != null &&
      (isSiteCheck || const <int>{401, 403, 410}.contains(status))) {
    return done(CheckClass.answers, ProbeOutcome.healthy, status: status);
  }

  final kind = isSiteCheck
      ? CheckClass.gone
      : status == null
      ? CheckClass.network
      : checkClassOfStatus(status);
  CheckResult refused() => done(
    kind,
    const {404, 410}.contains(status) && stream.interceptorHandle == null
        ? ProbeOutcome.gone
        : ProbeOutcome.unhealthy,
    status: status,
    fault: kind == CheckClass.network ? fault : null,
    retryAfter: kind == CheckClass.busy ? retryAfter : null,
  );
  final headDecides =
      status != null &&
      kind == CheckClass.gone &&
      !isSiteCheck &&
      !kGoneStatuses.contains(status);
  if (!headDecides && !headAfterError) return refused();

  final head = sourceClient();
  try {
    final resp = await _sendFollowing(
      head,
      'HEAD',
      uri,
      headers,
    ).timeout(timeout);
    if (resp.statusCode < 400) {
      _noteParts(
        stream.url,
        areUnknown:
            stream.interceptorHandle == null &&
            !_servesParts(resp) &&
            !isPlaylist(uri, resp.headers['content-type'], const []),
      );
      return done(
        CheckClass.answers,
        ProbeOutcome.healthy,
        status: resp.statusCode,
      );
    }
  } catch (_) {
    // No answer to the HEAD either.
  } finally {
    head.close();
  }
  return refused();
}

/// [headers] with [agent] for the name of who asks.
Map<String, String> _under(String agent, Map<String, String> headers) => {
  for (final MapEntry(:key, :value) in headers.entries)
    key: key.toLowerCase() == 'user-agent' ? agent : value,
};

/// Where a check's page has shown by then what it is.
const int _kSiteCheckBytes = 16 * 1024;

/// Whether [resp], a busy server's by its status, is a site's check: no waiting
/// makes that one less busy.
Future<bool> _isSiteCheck(http.StreamedResponse resp, Duration timeout) async {
  final said = triageChallengeHeaders(
    resp.statusCode,
    (name) => resp.headers[name],
  );
  if (said != ChallengeTriage.unsure) return said == ChallengeTriage.challenge;
  final head = <int>[];
  await _readHead(
    resp.stream,
    head,
    most: _kSiteCheckBytes,
  ).timeout(timeout, onTimeout: () {}).catchError((Object _) {});
  return triageChallengeBody(utf8.decode(head, allowMalformed: true)) ==
      ChallengeTriage.challenge;
}

/// Whether the server of [stream] sends its file from the middle on, which an
/// engine asks for as the viewer jumps there. Some answer the first kilobyte
/// that [checkSource] asks for with the whole file, as a cache does while it
/// fills, and send any later part. Null when there was no answer to that.
Future<bool?> sendsMiddle(
  StreamResult stream, {
  Duration timeout = kCheckTimeout,
}) async {
  final uri = parseAsWritten(stream.url);
  if (uri == null || !uri.hasScheme) return false;
  final from = (probedSizeOf(stream.url) ?? 2 * 1024 * 1024) ~/ 2;
  final client = sourceClient();
  try {
    final answer = await _sendFollowing(client, 'GET', uri, <String, String>{
      for (final MapEntry(:key, :value) in playbackHeaders(stream).entries)
        if (key.toLowerCase() != 'range') key: value,
      // With no end, as an engine asks: there are servers that only know parts
      // with one. Nothing of the answer is read but its head.
      'Range': 'bytes=$from-',
    }).timeout(timeout);
    return switch (answer.statusCode) {
      206 => true,
      200 || 416 => false,
      _ => null,
    };
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}

/// The most redirects a check follows, as dart:io's own default.
const int _kCheckRedirects = 5;

/// [method] for [uri] with [headers], its redirects followed here rather than
/// by dart:io, which puts its own Dart agent on the next hop: every hop
/// carries the source's headers, but for two that are for the asked server
/// alone. `Authorization` and `Host` go to no other, nor back to it from there.
/// A site check's cookies for https alone stay off plain http.
///
/// A redirect's address goes out as the site wrote it, as [uri] does.
Future<http.StreamedResponse> _sendFollowing(
  http.Client client,
  String method,
  Uri uri,
  Map<String, String> headers,
) async {
  var target = uri;
  var sent = headers;
  for (var hop = 0; ; hop++) {
    final request = http.Request(method, target)
      ..followRedirects = false
      ..headers.addAll(Clearance.instance.asMayGoTo(target, sent));
    final resp = await client.send(request);
    final location = resp.headers['location'];
    if (hop >= _kCheckRedirects ||
        location == null ||
        !const <int>{301, 302, 303, 307, 308}.contains(resp.statusCode)) {
      return resp;
    }
    // Hangs up the redirect's body.
    unawaited(resp.stream.listen(null).cancel());
    final next = resolveAsWritten(target, location);
    if (next == null) throw FormatException('No address to go on to', location);
    if (next.origin != target.origin) {
      sent = {
        for (final MapEntry(:key, :value) in sent.entries)
          if (!_forOneServer.contains(key.toLowerCase())) key: value,
      };
    }
    target = next;
  }
}

/// The headers that say who asks, and which of a server's sites is meant.
const Set<String> _forOneServer = {'authorization', 'host'};

/// What an answer to the ranged GET says about playing [url], which the
/// source names as [address].
ProbeOutcome _outcomeOf(
  String address,
  Uri url,
  http.BaseResponse resp,
  List<int> head,
) {
  _noteParts(address, areUnknown: false);
  final type = resp.headers['content-type'];
  if (isPlaylist(url, type, head)) return ProbeOutcome.healthy;
  if (isWebPage(type, head)) return ProbeOutcome.notVideo;
  // A media answer: its size is what the buffer rule sizes from.
  _rememberSize(address, resp);
  return _servesParts(resp) ? ProbeOutcome.healthy : ProbeOutcome.unseekable;
}

/// Whether the server that answered [resp] serves parts of a file, by what it
/// sent or by its own word.
bool _servesParts(http.BaseResponse resp) =>
    resp.statusCode == 206 ||
    resp.headers.containsKey('content-range') ||
    (resp.headers['accept-ranges']?.toLowerCase().contains('bytes') ?? false);

/// The addresses that have answered a HEAD alone, and not said there whether
/// their server sends parts. A [ProbeOutcome] doesn't carry that either. The
/// newest 64 are kept.
final Set<String> _unknownParts = <String>{};

/// Whether nobody knows if the server of [url] sends parts of its file: the
/// ranged GET got no answer, and the HEAD's says nothing about it. An engine
/// may still go anywhere in it.
bool partsAreUnknown(String url) => _unknownParts.contains(url);

void _noteParts(String url, {required bool areUnknown}) {
  _unknownParts.remove(url);
  if (!areUnknown) return;
  _unknownParts.add(url);
  if (_unknownParts.length > 64) _unknownParts.remove(_unknownParts.first);
}

/// The addresses that gave out an archive where a film should be. The newest 64
/// are kept.
final Set<String> _archives = <String>{};

/// Whether that is why [url] is no video ([ProbeOutcome.notVideo]), and not a web
/// page.
bool isKnownArchive(String url) => _archives.contains(url);

/// How the last check of an address got no answer, which a [ProbeOutcome] doesn't
/// say. The newest 64 are kept.
final Map<String, NetworkFault> _faults = <String, NetworkFault>{};

/// How the last check of [url] got no answer. Null where it got one.
NetworkFault? faultLastFoundAt(String url) => _faults[url];

/// The file sizes the health probe read, by address: what the buffer rule
/// sizes from (spec 1.2), which a [ProbeOutcome] doesn't carry. The newest 64
/// are kept.
final Map<String, int> _probedSizes = <String, int>{};

/// The size the health probe read for [url], in bytes, or null when it read
/// none.
int? probedSizeOf(String url) => _probedSizes[url];

/// A media answer's file size: the total of its `Content-Range`, or the
/// `Content-Length` of a 200, which is a server ignoring the range and
/// sending the whole file.
@visibleForTesting
int? fileSizeFromHeaders(int status, Map<String, String> headers) {
  final range = headers['content-range'];
  if (range != null) {
    final total = int.tryParse(range.split('/').last.trim());
    return total != null && total > 0 ? total : null;
  }
  if (status != 200) return null;
  final length = int.tryParse(headers['content-length'] ?? '');
  return length != null && length > 0 ? length : null;
}

void _rememberSize(String url, http.BaseResponse resp) {
  final size = fileSizeFromHeaders(resp.statusCode, resp.headers);
  if (size == null) return;
  _probedSizes.remove(url);
  _probedSizes[url] = size;
  if (_probedSizes.length > 64) _probedSizes.remove(_probedSizes.keys.first);
}

/// Up to [kProbeSniffBytes] from the start of [body], put into [head] as they
/// come. Leaving the loop early cancels the subscription, so the rest is never
/// read.
Future<void> _readHead(
  Stream<List<int>> body,
  List<int> head, {
  int most = kProbeSniffBytes,
}) async {
  await for (final chunk in body) {
    final room = most - head.length;
    head.addAll(chunk.length > room ? chunk.sublist(0, room) : chunk);
    if (head.length >= most) break;
  }
}
