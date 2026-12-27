/// Finds a link for a download that has none any more, or none yet (plan 5D,
/// R13 and R15).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart'
    show immutable, mapEquals, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        StreamQualityTier,
        StreamResult,
        StremioTitle,
        TitleTarget,
        closestFirst,
        kTmdbItemSource,
        tierOfLink;
import 'package:sky_data/sky_data.dart' show DownloadRecord;
import 'package:sky_downloads/sky_downloads.dart' show StreamWish;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CloudStreamRuntime,
        ExtensionBlocked,
        ExtensionCancelled,
        ExtensionFailure,
        ExtensionHttpFailed,
        ExtensionNeedsPerson,
        HeightOrder,
        SkyStreamRuntime,
        StremioAddon,
        StremioMeta,
        StremioRuntime;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/link_problem.dart';
import 'package:skystream/common/downloads/release_name.dart';
import 'package:skystream/common/downloads/site_check.dart'
    show isInternetThere, linkCheckProvider;
import 'package:skystream/common/downloads/stream_choice.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridAnswer,
        DebridCancelled,
        DebridDirect,
        DebridLink,
        DebridNothing,
        DebridWhy,
        debridServiceProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show LinkGap, LinkGatherer, nuvioRequestOf, stremioRequestOf;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/stremio_addon_place.dart'
    show stremioAddonByRef;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_kind.dart' show playedEntryOf;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/sources/episode_link_finder.dart';
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;

part 'link_finder.g.dart';

/// A download that needs a link.
@immutable
final class WantedLink {
  const WantedLink({
    required this.title,
    required this.item,
    this.episode,
    required this.address,
    this.dead,
    this.like,
    this.size,
    this.guess,
    this.room,
    this.hasPart = false,
    this.isAsked = false,
    this.isUnclear = false,
    this.streamAddonUrl,
    this.isFetched = false,
    this.isSentAnew = false,
    this.fetched,
    this.fetchedRef,
    this.isPicked = false,
  });

  /// What [record] needs, for a film that may have [room] bytes. With [isAsked] a
  /// person has just pressed Retry.
  factory WantedLink.of(
    DownloadRecord record, {
    int? room,
    bool isAsked = false,
    bool isSentAnew = false,
  }) {
    final dead = SavedLink.read(record.link);
    final key = record.key;
    final saved = record.title.toItem();
    // Where v2 knew no TMDB number for a title of AniList's, it kept that one's
    // in its place. At TMDB it is another title.
    final item = saved.source == kAniListItemSource
        ? saved.copyWith(keepTmdbId: false)
        : saved;
    // One saved without its episode is a series whose list has no other.
    final entry =
        record.episode?.toEpisode() ??
        (item.episodes?.length == 1 ? item.episodes!.first : null);
    final episode = key.episode == null ? null : entry;
    // As a title's page asks for it: v2 saved a film's one entry as its episode.
    final played = episode ?? item.episodes?.firstOrNull ?? entry;
    final fetch = DebridFetch.read(record.link);
    return WantedLink(
      title: SavedTitle.ofRecord(record),
      item: item.url.isEmpty ? item.copyWith(url: key.title) : item,
      episode: episode,
      address: switch (played?.url) {
        final address? when address.trim().isNotEmpty => address,
        _ => item.url,
      },
      dead: dead,
      like: dead == null
          ? LinkPattern.read(record.link)
          : LinkPattern.ofSaved(dead),
      size: dead == null || dead.isStream ? null : record.totalBytes,
      guess: dead != null && dead.isStream ? record.totalBytes : null,
      room: room,
      hasPart: dead != null && (record.receivedBytes ?? 0) > 0,
      isAsked: isAsked,
      isUnclear:
          entry == null &&
          (key.episode != null ||
              item.contentType != MultimediaContentType.movie &&
                  (item.episodes?.length ?? 0) > 1),
      streamAddonUrl: record.title.streamAddonUrl,
      isFetched: fetch != null,
      isSentAnew: isSentAnew,
      fetched: fetch?.torrent,
      fetchedRef: fetch?.addonRef,
      isPicked: fetch?.isChosen ?? false,
    );
  }

  /// The title as it was saved: who is asked for the link.
  final SavedTitle title;
  final MultimediaItem item;

  /// The episode, or null for a film.
  final Episode? episode;

  /// What its provider is asked for: the episode's address or the film's.
  final String address;

  /// The link that no longer works, or null for one that never had any.
  final SavedLink? dead;

  /// What the new one is to be like, or null when nobody has said so.
  final LinkPattern? like;

  /// How large the film is behind [dead], when that is known.
  final int? size;

  /// How large it is about, when it is a stream.
  final int? guess;

  /// How many bytes it may have where it goes, or null when nobody knows.
  final int? room;

  /// Whether something of it is there already.
  final bool hasPart;

  /// What to choose of a stream, where the download has chosen before.
  StreamWish? get wish =>
      dead?.wishFor(hasPart: hasPart, room: room, size: guess);

  /// Whether there is room for a film of [bytes], as far as anybody knows.
  bool hasRoomFor(int? bytes) =>
      bytes == null || room == null || bytes <= room!;

  /// Whether a person has just asked for it. One that comes by itself mustn't
  /// make the film poorer.
  final bool isAsked;

  /// Whether it is an episode, and nobody knows any more which. Another one in
  /// its place would be worse than none.
  final bool isUnclear;

  /// Whether debrid was asked for it before, and fetches it since then.
  final bool isFetched;

  /// The address of the add-on that had [dead], if one had ([LinkFound]).
  final String? streamAddonUrl;

  /// The torrent that debrid has been fetching for it, if that is known.
  final StreamResult? fetched;

  /// The add-on that has [fetched], by its ref (`stremioAddonRef`).
  final String? fetchedRef;

  /// Whether the person has picked [fetched]. Then no other torrent goes to
  /// their account in its place.
  final bool isPicked;

  /// Whether [fetched] may be sent there once more, if it has failed there: the
  /// person has pressed Retry, and debrid wasn't asked since.
  final bool isSentAnew;

  /// Says nothing of it: it holds a link.
  @override
  String toString() => 'WantedLink(hidden)';
}

/// What became of a search for a link.
sealed class LinkSearch {
  const LinkSearch();
}

/// There is one: [link], a film of so many [bytes] as far as its site says, or
/// a stream of about as many.
final class LinkFound extends LinkSearch {
  const LinkFound(
    this.link, {
    this.bytes,
    this.isStream = false,
    this.streamAddonUrl,
  });

  final StreamResult link;
  final int? bytes;
  final bool isStream;

  /// The address of the Stremio add-on that has [link], which is the one to ask
  /// for the next episode; null for a provider's or a scraper's. It can hold a
  /// person's key.
  final String? streamAddonUrl;

  @override
  String toString() => 'LinkFound(hidden)';
}

/// The person's debrid service is the one to make the link, and there is a reason
/// why it doesn't.
final class DebridCant extends LinkSearch {
  const DebridCant(this.why, {this.torrent});

  /// Any but [DebridWhy.busy], which passes by itself: that is a [NotNow].
  final DebridWhy why;

  /// What it fetches, where it isn't what the dead link was made from.
  final StreamResult? torrent;

  @override
  String toString() => 'DebridCant(${why.name})';
}

/// Everybody has answered, and nobody has one that fits.
final class NoLinkFound extends LinkSearch {
  const NoLinkFound();
}

/// Nobody could be asked, or nobody has answered yet. It says nothing of the
/// link, so another search follows later.
final class NotNow extends LinkSearch {
  const NotNow(this.why, {this.tooLarge});

  final NotNowReason why;

  /// One that there is, though not the room for it. It is the answer when nobody
  /// says anything of another.
  final LinkFound? tooLarge;
}

enum NotNowReason {
  /// There is no internet.
  noInternet,

  /// The time was up before anybody answered, their site is down, or nobody has
  /// one as far as they say: whoever was too slow is among these.
  timeUp,

  /// The extensions aren't loaded: they still are being, or this start of the
  /// app leaves them out.
  noExtensions,

  /// The person's debrid service fetches the file. As an answer: it was too busy
  /// just now to say how far it is.
  debridFetches,
}

/// Finds the link of a download.
abstract interface class LinkFinder {
  /// Looks for a link that [wanted] fits, where its title is from.
  ///
  /// **Nobody waits for it.** No bot check, no captcha and no window of an
  /// extension comes up for it: an extension that wants one of these counts as
  /// one that has no link. Debrid is asked for what it has made the dead link
  /// from; or for a torrent of an episode, where the person's first one came from
  /// there. Nobody else's download ever sends a torrent anywhere.
  ///
  /// [isInCompany] says whether another film from the site of a link is on its
  /// way. It never throws, and ends soon when [scope] is cancelled; what it says
  /// then counts for nothing.
  Future<LinkSearch> find(
    WantedLink wanted, {
    required bool Function(StreamResult link) isInCompany,
    required CallScope scope,
  });
}

/// The links that the provider of [ProviderOrigin] has for an address, asked
/// for while nobody waits. A provider that isn't there throws an
/// [ExtensionFailure], as one that fails does.
typedef ProviderLinks = Future<List<StreamResult>> Function(
  ProviderOrigin origin,
  String address, {
  required CallScope scope,
});

/// The links that the add-ons and the scrapers have for [wanted], which is
/// [title], one of an add-on's own catalogue: asked for while nobody waits. Null
/// when there is nobody to ask.
typedef AddonLinks = Future<List<StreamResult>?> Function(
  StremioTitle title,
  WantedLink wanted, {
  required CallScope scope,
});

/// What the debrid service that is signed in to now has for the file that a link
/// was, or is to be, [madeFrom]: `DebridService.unrestrictForDownload`.
typedef DebridAgain = Future<DebridAnswer> Function(
  ({String magnet, String? filename}) madeFrom, {
  required bool isEpisode,
  required bool wantsSeason,
  required bool isSent,
  required bool isAsked,
  required CallScope scope,
});

/// The details of [title] with the add-on that gave them, or null when no add-on
/// has any.
typedef AddonMeta = Future<({StremioMeta meta, StremioAddon addon})?> Function(
  StremioTitle title, {
  required CallScope scope,
});

/// The providers there are, as soon as [isEnough] is known of them, or as they
/// stand after the time given.
typedef ProvidersOnceKnown = Future<SearchableProviders?> Function(
  bool Function(SearchableProviders? providers) isEnough,
  Duration within,
);

/// The app's [LinkFinder].
///
/// A provider's title is asked of its provider, one of an add-on's own catalogue
/// as its page's sources are ([AddonLinks]), and one of TMDB of [EpisodeLinks].
/// What comes back is tried in the order of [linksToTry], three at most, each
/// with the check that a person's own choice gets.
///
/// **A link that debrid had made is asked for at debrid first,** and there for
/// that torrent and that file name alone: it is the very same file, so the
/// download goes on where it stood. The others are asked only when debrid has it
/// no more. Where the account is in the way instead, the person hears that, and
/// the others are asked when the person presses Retry nevertheless.
///
/// **An episode whose first one debrid had made** can be a torrent too: one that
/// is no higher and speaks the same language. The first that fits is it, also
/// when debrid has to fetch it: whoever sent it three at once would fill the
/// person's account.
///
/// **Nobody knows how large a torrent is before debrid has it.** In the place of
/// one for which there is no room, also of one that was waited for, only one that
/// is known to be lower goes there, and two of these at most in one search. A link
/// that is as high and needs no debrid comes before it.
final class AppLinkFinder implements LinkFinder {
  const AppLinkFinder({
    required this._providers,
    required this._ofProvider,
    required this._ofAddons,
    required this._ofDebrid,
    required this._addonBy,
    required this._episodeLinks,
    required this._check,
    required this._sites,
    required this._isOnline,
    required this._choice,
    this.loadWithin = const Duration(minutes: 1),
    this.answerWithin = const Duration(seconds: 90),
  });

  final ProvidersOnceKnown _providers;
  final ProviderLinks _ofProvider;
  final AddonLinks _ofAddons;
  final DebridAgain _ofDebrid;

  /// The add-on with a ref, or null when it isn't there any more.
  final ExtensionId? Function(String ref) _addonBy;

  /// Null when there is nobody to ask.
  final EpisodeLinks? Function() _episodeLinks;
  final LinkCheck _check;
  final DownloadSites _sites;
  final Future<bool> Function() _isOnline;

  /// The person's settings, for a download of which nobody knows what it was
  /// like.
  final StreamChoice _choice;

  /// How long the extensions may take to load, and how long to answer.
  final Duration loadWithin;
  final Duration answerWithin;

  /// How many links are tried in one search, and how many beside them that are
  /// larger than there is room for.
  static const int triesMost = 3;
  static const int tooLargeMost = 6;

  /// How many torrents are sent to debrid in one search because one before them
  /// was too large, beside [triesMost]. Each stays in the person's account.
  static const int lowerTorrentsMost = 2;

  /// With less room than this the drive is as good as full, and no lower one is
  /// sent: about a small episode, or a tenth of the first that was too large.
  static const int smallestEpisode = 300 * 1000 * 1000;
  static const int smallerMost = 10;

  @override
  Future<LinkSearch> find(
    WantedLink wanted, {
    required bool Function(StreamResult link) isInCompany,
    required CallScope scope,
  }) async {
    final asking = CallScope(parent: scope);
    try {
      final again = await _again(wanted, isInCompany, scope: asking);
      if (scope.isCancelled) return const NoLinkFound();
      final tooLarge = switch (again) {
        LinkFound(:final bytes)
            when !wanted.hasPart && !wanted.hasRoomFor(bytes) =>
          again,
        _ => null,
      };
      // Nobody knew how large a torrent is while debrid fetched it. The person's
      // own choice stays.
      final isTorrentTooLarge = tooLarge != null && wanted.fetched != null;
      final isLeftOut = switch (again) {
        DebridCant(:final why) => wanted.isAsked && why != DebridWhy.fetching,
        _ when isTorrentTooLarge => !wanted.isPicked,
        // The same file again, and it is too large by now.
        _ => wanted.isAsked && tooLarge != null,
      };
      if (again != null && !isLeftOut) return again;
      final found = await _search(
        wanted,
        isInCompany,
        tooLarge: isTorrentTooLarge ? tooLarge : null,
        scope: asking,
      );
      return switch (found) {
        LinkFound() => found,
        // Debrid fetches a lower one now, or somebody may have one later.
        DebridCant() when isTorrentTooLarge => found,
        NotNow(:final why) when isTorrentTooLarge => NotNow(
          why,
          tooLarge: tooLarge,
        ),
        // What stands in the way at debrid is the better word than "no link".
        _ => again ?? found,
      };
    } on Object catch (error) {
      // Its text can hold an address.
      talker.warning('Downloads: no link was looked for: ${error.runtimeType}');
      return const NoLinkFound();
    } finally {
      asking.cancel();
    }
  }

  /// What debrid says of the file that the dead link of [wanted] led to, or null
  /// when it wasn't debrid's, or debrid has it no more.
  Future<LinkSearch?> _again(
    WantedLink wanted,
    bool Function(StreamResult link) isInCompany, {
    required CallScope scope,
  }) async {
    if (wanted.fetched case final torrent?) {
      final by = switch (wanted.fetchedRef) {
        final ref? => _addonBy(ref),
        _ => null,
      };
      return _firstGood(
        [by == null ? torrent : torrent.copyWith(finder: by)],
        wanted,
        like: wanted.like ?? const LinkPattern(),
        isInCompany: isInCompany,
        scope: scope,
      );
    }
    final dead = wanted.dead;
    final madeFrom = dead?.madeFrom;
    if (dead == null || madeFrom == null) return null;
    final answer = await _ofDebrid(
      madeFrom,
      isEpisode: wanted.episode != null,
      // That file alone, whatever else its torrent holds.
      wantsSeason: false,
      isSent: wanted.isFetched,
      isAsked: wanted.isAsked,
      scope: scope,
    );
    if (scope.isCancelled) return null;
    switch (answer) {
      case DebridDirect(:final link):
        final like = LinkPattern.ofSaved(dead);
        return _firstGood(
          [
            for (final it in [_madeAgain(wanted, dead, link)])
              if (problemOf(it) == null && !_isDead(it, dead, _sites)) it,
          ],
          wanted,
          like: like,
          isInCompany: isInCompany,
          scope: scope,
        );
      case DebridNothing(why: DebridWhy.busy):
        return _debridIsBusy(wanted);
      case DebridNothing(:final why?):
        return DebridCant(why);
      case DebridNothing() || DebridCancelled():
        return null;
    }
  }

  /// Debrid is down, or was asked too often. What it fetches already isn't given
  /// up for that.
  Future<NotNow> _debridIsBusy(
    WantedLink wanted, {
    LinkFound? tooLarge,
  }) async => NotNow(
    !await _isOnline()
        ? NotNowReason.noInternet
        : wanted.isFetched
        ? NotNowReason.debridFetches
        : NotNowReason.timeUp,
    tooLarge: tooLarge,
  );

  /// [link], which debrid has made in the place of [dead] from the same file.
  static StreamResult _madeAgain(
    WantedLink wanted,
    SavedLink dead,
    DebridLink link,
  ) => LinkPattern.ofSaved(dead).toStream().copyWith(
    url: link.url,
    madeFrom: dead.madeFrom,
    finder: switch (wanted.streamAddonUrl) {
      final address? => ExtensionId(ExtensionSystem.stremio, address),
      _ => null,
    },
  );

  /// Asks everybody else for the link of [wanted]. For [tooLarge], the torrent
  /// that it has waited for, there is no room.
  Future<LinkSearch> _search(
    WantedLink wanted,
    bool Function(StreamResult link) isInCompany, {
    required LinkFound? tooLarge,
    required CallScope scope,
  }) async {
    try {
      final found = await _ask(wanted, scope);
      if (scope.isCancelled) return const NoLinkFound();
      final StreamWish(:atMost, :mostShown) = await _choice();
      final highest = [?atMost, ?mostShown].minOrNull;
      final like = wanted.like ?? LinkPattern(height: highest);
      final search = found == null
          ? null
          : await _firstGood(
              linksToTry(
                found,
                wanted,
                like: like,
                atMost: highest,
                sites: _sites,
              ),
              wanted,
              like: like,
              atMost: highest,
              tooLarge: tooLarge,
              isInCompany: isInCompany,
              scope: scope,
            );
      if (search != null) return search;
      return scope.isCancelled || await _isOnline()
          ? const NoLinkFound()
          : const NotNow(NotNowReason.noInternet);
    } on TimeoutException {
      return const NotNow(NotNowReason.timeUp);
    } on _NoAnswer {
      return await _isOnline()
          ? const NotNow(NotNowReason.timeUp)
          : const NotNow(NotNowReason.noInternet);
    } on _NoExtensions {
      return const NotNow(NotNowReason.noExtensions);
    }
  }

  /// The links there are for [wanted], in the order to play them in, or null
  /// when nobody can be asked.
  Future<List<StreamResult>?> _ask(WantedLink wanted, CallScope scope) async {
    if (wanted.isUnclear) return null;
    final title = wanted.title;
    final providers = await _providers(
      (providers) => _isKnown(title, providers),
      loadWithin,
    );
    if (scope.isCancelled) return null;
    final target = savedTitleTarget(title, view: providers);
    if (target == null &&
        (providers == null || waitsForProviders(title, providers))) {
      throw const _NoExtensions();
    }
    if (target is! ProviderTitle) {
      return _askSources(wanted, target, providers, scope);
    }
    if (wanted.address.trim().isEmpty) return null;
    final entry = providers?.entryFor(target.plugin, provider: target.provider);
    if (entry == null || entry.state != SearchableState.ready) {
      if (_isKnown(title, providers) && !(providers?.safeStart ?? true)) {
        return null;
      }
      throw const _NoExtensions();
    }
    try {
      return await _ofProvider(
        ProviderOrigin(plugin: target.plugin, provider: target.provider),
        wanted.address,
        scope: scope,
      ).timeout(answerWithin);
    } on ExtensionFailure catch (failure) {
      if (_isDown(failure)) throw const _NoAnswer();
      return null;
    }
  }

  /// Asks the add-ons and the scrapers for [wanted], which no provider has: a
  /// title of TMDB, or one of an add-on's own catalogue. For any other, such as
  /// one that AniList alone knows, there is nobody to ask.
  Future<List<StreamResult>?> _askSources(
    WantedLink wanted,
    TitleTarget? target,
    SearchableProviders? providers,
    CallScope scope,
  ) async {
    final item = wanted.item;
    final isOfTmdb =
        item.source == kTmdbItemSource &&
        (item.tmdbId != null || (item.imdbId?.trim() ?? '').isNotEmpty);
    if (target is! StremioTitle && !isOfTmdb) return null;
    if (providers?.safeStart ?? false) throw const _NoExtensions();
    final List<StreamResult>? found;
    if (target is StremioTitle) {
      if (providers?.stremioPending ?? true) throw const _NoExtensions();
      try {
        found = await _ofAddons(
          target,
          wanted,
          scope: scope,
        ).timeout(answerWithin);
      } on ExtensionFailure catch (failure) {
        if (_isDown(failure)) throw const _NoAnswer();
        return null;
      }
    } else {
      // Nothing says what played: they would stop at the first that is like it,
      // and that is the dead one.
      found = await _episodeLinks()
          ?.find(
            item,
            episode: wanted.episode,
            ahead: true,
            // Whoever kept an answer has the dead link in it.
            again: wanted.dead != null,
            scope: scope,
          )
          .timeout(answerWithin);
    }
    // It doesn't say whether they have none, or were too slow.
    if (found?.isEmpty ?? false) throw const _NoAnswer();
    return found;
  }

  /// Whether [failure] says nothing of the title: a site that is down for ten
  /// minutes has its links again after that. A provider's own code says so in
  /// words of its own, as it does of any fault of its, so whatever isn't known to
  /// last counts as that.
  static bool _isDown(ExtensionFailure failure) => switch (failure) {
    ExtensionCancelled() ||
    ExtensionNeedsPerson() ||
    ExtensionBlocked() => false,
    ExtensionHttpFailed(:final status) => status == 429 || status >= 500,
    _ => true,
  };

  /// Whether [providers] say who has the links of [title], or that nobody has.
  static bool _isKnown(SavedTitle title, SearchableProviders? providers) {
    if (providers == null || waitsForProviders(title, providers)) {
      return providers?.safeStart ?? false;
    }
    return switch (savedTitleTarget(title, view: providers)) {
      ProviderTitle(:final plugin, :final provider) =>
        providers.entryFor(plugin, provider: provider)?.state !=
            SearchableState.pending,
      StremioTitle() => providers.safeStart || !providers.stremioPending,
      _ => true,
    };
  }

  /// The first of [links] that can be saved in the place of [wanted], or null.
  /// In the place of one for which there is no room the next lower one is tried,
  /// and it is only taken when there is no other: the download says so then.
  /// [tooLarge] is a torrent of which that is known already.
  Future<LinkSearch?> _firstGood(
    List<StreamResult> links,
    WantedLink wanted, {
    required LinkPattern like,
    int? atMost,
    LinkFound? tooLarge,
    required bool Function(StreamResult link) isInCompany,
    required CallScope scope,
  }) async {
    final height = tierOfLink(like.toStream());
    LinkFound? first;
    LinkFound? busy;
    // How high the lowest torrent is for which debrid was busy, 0 for one that
    // says no height.
    int? busyAt;
    var tries = 0, larger = 0, lowerTorrents = 0;
    // What a torrent has to be lower than: one that was too large, or a link
    // after it. Null before there is one, and 0 after one that says no height.
    var tooHigh = tooLarge == null ? null : heightOfLink(tooLarge.link) ?? 0;
    // Of those that are as high the ones without debrid first: they leave nothing
    // in the person's account. Not one that names other languages alone.
    bool isFirst(StreamResult link) =>
        !isTorrentLink(link) &&
        (languagesOf(link).isEmpty || speaksAlike(link, like));
    List<StreamResult> nextOf(List<StreamResult> links, {int? than}) =>
        lowerFirst([
          ...links.where(isFirst),
          ...links.whereNot(isFirst),
        ], than: than ?? atMost);
    var left = tooLarge == null
        ? links
        : nextOf(links, than: heightOfLink(tooLarge.link));
    while (left.isNotEmpty && tries < triesMost) {
      final offered = left.first;
      left = left.sublist(1);
      final isTorrent = isTorrentLink(offered);
      final lines = heightOfLink(offered);
      final isLowerTorrent = isTorrent && tooHigh != null;
      if (isLowerTorrent) {
        // One that is as high would hardly be smaller, and stay there for
        // nothing.
        final isWorthIt =
            lines != null &&
            lines < tooHigh &&
            lowerTorrents < lowerTorrentsMost &&
            wanted.hasRoomFor(
              math.min((tooLarge?.bytes ?? 0) ~/ smallerMost, smallestEpisode),
            );
        if (!isWorthIt) continue;
        lowerTorrents++;
      } else {
        tries++;
      }
      var link = offered;
      if (isTorrent) {
        final madeFrom = (
          magnet: offered.url,
          filename: nameInMagnet(offered.url),
        );
        final answer = await _ofDebrid(
          madeFrom,
          isEpisode: wanted.episode != null,
          wantsSeason: wanted.episode != null,
          isSent: offered.url == wanted.fetched?.url && !wanted.isSentAnew,
          isAsked: wanted.isAsked,
          scope: scope,
        );
        if (scope.isCancelled) return null;
        switch (answer) {
          case DebridDirect(link: DebridLink(:final url)):
            link = offered.copyWith(
              url: url,
              headers: const {},
              madeFrom: madeFrom,
            );
          case DebridNothing(why: DebridWhy.busy):
            busyAt = math.min(busyAt ?? lines ?? 0, lines ?? 0);
            continue;
          case DebridNothing(:final why?)
              when isLowerTorrent && why != DebridWhy.fetching:
            // The account takes no more. It has made the first one, so the room is
            // what stands in the way.
            lowerTorrents = lowerTorrentsMost;
            continue;
          case DebridNothing(:final why?):
            return first ?? DebridCant(why, torrent: offered);
          case DebridNothing() || DebridCancelled():
            continue;
        }
      }
      final LinkAnswer(:problem, :bytes, :isStream) = await _check.ask(
        link,
        inCompany: isInCompany(link),
        room: wanted.room,
        wish: wanted.wish,
        scope: scope,
      );
      if (scope.isCancelled) return null;
      if (problem == DownloadProblem.noNetwork) {
        return const NotNow(NotNowReason.noInternet);
      }
      final isAsHigh = tierOfLink(link) == height;
      final isSame = !isStream && bytes != null && bytes == wanted.size;
      // Where nobody says how high they are, only the size tells: another film
      // would throw away what is there, for a poorer one perhaps.
      final isAnother =
          height == StreamQualityTier.unknown &&
          wanted.hasPart &&
          wanted.size != null &&
          (isStream || bytes != null);
      if (!isSame && !_mayBePoorer(wanted) && (!isAsHigh || isAnother)) {
        continue;
      }
      // Its site turns people away just now. The download waits for that by
      // itself, if nobody else has one.
      if (problem == DownloadProblem.siteBusy) {
        busy ??= LinkFound(link, streamAddonUrl: _addonOf(link));
      }
      if (problem != null) continue;
      if (_isClip(bytes, wanted, isAsHigh: isAsHigh, isGuess: isStream)) {
        continue;
      }
      final good = LinkFound(
        link,
        bytes: bytes,
        isStream: isStream,
        streamAddonUrl: _addonOf(link),
      );
      // What is there goes on with the same file, and nothing comes twice.
      if (isSame) return good;
      // Only a stream's part can be worth something to another link of its. For
      // any other the film begins anew, and needs room for all of it.
      final goesOn =
          wanted.hasPart && isStream && (wanted.dead?.isStream ?? false);
      if (!goesOn && !wanted.hasRoomFor(bytes)) {
        tooLarge ??= good;
        if (!isLowerTorrent && larger++ < tooLargeMost) tries--;
        if (isTorrent) {
          tooHigh = lines ?? 0;
        } else if (tooHigh != null && lines != null) {
          tooHigh = math.min(tooHigh, lines);
        }
        // One that is as high or higher wouldn't fit either.
        if (busyAt != null && lines != null && lines <= busyAt) busyAt = null;
        left = nextOf(left, than: lines);
        continue;
      }
      first ??= good;
      if (!wanted.hasPart) return first;
      // Of a stream only another one can bring the rest. Whether it is the same
      // one shows when it is fetched.
      if (wanted.dead?.isStream ?? false) {
        if (isStream && isAsHigh) return good;
      } else if (wanted.size == null) {
        return first;
      }
    }
    if (first == null && busy == null && busyAt != null) {
      return _debridIsBusy(wanted, tooLarge: tooLarge);
    }
    return first ?? busy ?? tooLarge;
  }

  /// The add-on that has [link], by its id, which is its address.
  static String? _addonOf(StreamResult link) => switch (link.finder) {
    ExtensionId(system: ExtensionSystem.stremio, :final id) => id,
    _ => null,
  };

  static bool _mayBePoorer(WantedLink wanted) =>
      wanted.isAsked || wanted.dead == null;

  /// Whether a film of so many [bytes] is only a clip in the place of [wanted]:
  /// many a site puts one there when a film is gone. A lower film is smaller by
  /// nature, and a guess can be wrong, but not by that much.
  static bool _isClip(
    int? bytes,
    WantedLink wanted, {
    required bool isAsHigh,
    required bool isGuess,
  }) {
    final size = wanted.size ?? wanted.guess;
    if (bytes == null || size == null) return false;
    final isExact = !isGuess && wanted.guess == null;
    return bytes < size / (isAsHigh && isExact ? 2 : 20);
  }
}

/// Those of [found] that can be tried for [wanted], the closest to [like] first:
/// none that is known to be higher, none that can't be saved, and not the dead
/// one again.
///
/// A torrent is among them only where debrid had made the first episode's link
/// ([LinkPattern.isDebrid]), and only one that [speaksAlike]. In the place of one
/// that the person has picked there is none: nobody has asked for another.
///
/// By itself a download only takes one that is as high. One whose height is
/// another can still be the very same file, so it is tried after them, if the
/// size of the old one is known: nothing else tells.
///
/// One that may be poorer is the next lower one that there is, whatever order an
/// extension has them in.
///
/// When [like] says no height, [atMost] counts, the person's own limit or what
/// this device can show: of those that are as close, the higher ones come last.
/// And when nobody has said what it is to be like, the best one is the first.
List<StreamResult> linksToTry(
  List<StreamResult> found,
  WantedLink wanted, {
  required LinkPattern like,
  required int? atMost,
  required DownloadSites sites,
}) {
  final pattern = like.toStream();
  final height = tierOfLink(pattern);
  final isKnown = height != StreamQualityTier.unknown;
  final takesTorrents =
      like.isDebrid && wanted.dead == null && !wanted.isPicked;
  bool canBe(StreamResult link) =>
      problemOf(link) == null ||
      takesTorrents &&
          link.url.toLowerCase().startsWith('magnet:') &&
          link.url != wanted.fetched?.url &&
          speaksAlike(link, like);
  final isLimited = !isKnown && wanted.dead == null && atMost != null;
  bool isOver(StreamResult link) =>
      isLimited && (heightOfLink(link) ?? 0) > atMost;
  final ranked = [
    ...found.where((link) => !isOver(link)),
    ...found.where(isOver),
  ];
  final seen = <String>{};
  final fitting = [
    for (final link in closestFirst(ranked, playing: pattern))
      if (!(isKnown && tierOfLink(link).index > height.index) &&
          canBe(link) &&
          !_isDead(link, wanted.dead, sites) &&
          seen.add('${webAddressOf(link) ?? link.url}'))
        link,
  ];
  bool isAsHigh(StreamResult link) => tierOfLink(link) == height;
  final takesOthers =
      wanted.isAsked || wanted.dead == null || wanted.size != null;
  if (!isKnown && takesOthers) {
    if (wanted.like != null) return fitting;
    return [
      ...lowerFirst(fitting.where((link) => !isOver(link))),
      ...fitting.where(isOver),
    ];
  }
  // A poorer one of the same source comes after an equal one of another.
  final others = fitting.where((link) => !isAsHigh(link));
  return [
    ...fitting.where(isAsHigh),
    if (wanted.isAsked || wanted.dead == null)
      // One that says no height can be the very file of which a part is there.
      ...lowerFirst(
        others,
        isUnknownFirst: wanted.hasPart && wanted.size != null,
      )
    else if (takesOthers)
      ...others,
  ];
}

/// [links] from the highest down, those of one height in the order they have.
/// Those that say no height come after them, or before with [isUnknownFirst], and
/// those that are higher [than] one that was too large last.
List<StreamResult> lowerFirst(
  Iterable<StreamResult> links, {
  int? than,
  bool isUnknownFirst = false,
}) {
  int rank(StreamResult link) => switch (heightOfLink(link)) {
    null => isUnknownFirst ? -100000 : 1,
    final height when than != null && height > than => 2,
    final height => -height,
  };
  return links.sortedByCompare(rank, (a, b) => a.compareTo(b));
}

/// Whether [link] is the [dead] one again. The same address with other headers
/// isn't: a site can keep its key there.
bool _isDead(StreamResult link, SavedLink? dead, DownloadSites sites) {
  if (dead == null || webAddressOf(link) != dead.address) return false;
  final again = SavedLink.of(
    link,
    siteOf: sites.siteOf,
    checkCookies: {...sites.cookiesFor(dead.address).keys},
  );
  return again != null && mapEquals(again.headers, dead.headers);
}

final class _NoExtensions implements Exception {
  const _NoExtensions();
}

/// Whoever was asked has said nothing of the title.
final class _NoAnswer implements Exception {
  const _NoAnswer();
}

/// The [ProviderLinks] of the app's runtimes, each read at each call. At
/// [CallPriority.background] neither shows anything of an extension's.
@visibleForTesting
ProviderLinks providerLinksOf({
  required SkyStreamRuntime Function() skyStream,
  required CloudStreamRuntime Function() cloudStream,
}) => (origin, address, {required scope}) async {
  const priority = CallPriority.background;
  switch (servedProviderOf(
    origin,
    skyStream: skyStream,
    cloudStream: cloudStream,
  )) {
    case ServedSkyStream(:final provider):
      return provider.loadStreams(address, scope: scope, priority: priority);
    case ServedCloudStream(:final provider):
      final links = await provider.loadStreams(
        address,
        scope: scope,
        priority: priority,
      );
      return links.streams;
  }
};

/// The [AddonMeta] of the app's runtime, read at each call: what the title's
/// page loads (`AppTitleService.load`), at [CallPriority.background].
@visibleForTesting
AddonMeta addonMetaOf(StremioRuntime Function() stremio) =>
    (title, {required scope}) {
      final runtime = stremio();
      final listing = runtime.enabledAddons
          .where((addon) => stremioAddonRef(addon.id) == title.addonRef)
          .firstOrNull;
      return runtime.meta(
        title.type,
        title.id,
        addonUrl: listing?.manifestUrl,
        scope: scope,
        priority: CallPriority.background,
      );
    };

/// The [AddonLinks] of the app: what the sources panel of the title's page asks
/// for, of the same ones, at [CallPriority.background]. They have as long as the
/// links of TMDB's titles, and after that nobody goes on.
///
/// The details are asked for first, as the page does: a film can have an id for
/// its links that only they name.
@visibleForTesting
AddonLinks addonLinksOf({
  required AddonMeta meta,
  required SourcesCalls Function() calls,
  required String? Function(String tag) Function() languageName,
  required Future<HeightOrder?> Function() heights,
}) => (title, wanted, {required scope}) async {
  final said = await meta(title, scope: scope);
  if (said == null || scope.isCancelled) return const [];
  final loaded = LoadedTitle(
    said.meta.toMultimediaItem(
      addonUrl: said.addon.manifestUrl,
      addonName: said.addon.name,
    ),
    StremioOrigin(meta: said.meta, addon: said.addon),
  );
  final type = loaded.item.addonType ?? said.meta.type;
  // A show that had one episode when it was saved can have more by now.
  final episode =
      wanted.episode ??
      (playedEntryOf(loaded.item, null, type: type) == null
          ? playedEntryOf(wanted.item, null, type: type)
          : null);
  final asked = calls();
  // Asked for at once, so that the links don't wait for it.
  final order = heights();
  final finders = CallScope(parent: scope);
  final over = Completer<void>();
  void end() {
    if (!over.isCompleted) over.complete();
  }

  final limit = Timer(EpisodeLinkFinder.findersLimit, end);
  unawaited(finders.whenCancelled.then((_) => end()));
  try {
    late final LinkGatherer gatherer;
    // It tells of the next change only once this one was looked at.
    void look() {
      if (!gatherer.snapshot.isGathering) end();
    }

    gatherer = LinkGatherer(
      calls: asked,
      stremio: stremioRequestOf(loaded, episode),
      nuvio: nuvioRequestOf(loaded.item, episode, hasTmdbKey: asked.hasTmdbKey),
      scope: finders,
      onChange: look,
      priority: CallPriority.background,
      again: wanted.dead != null,
    );
    // It tells nothing while it is made.
    look();
    await over.future;
    if (scope.isCancelled) return const [];
    final gathered = gatherer.snapshot;
    final isNobodyThere =
        !gathered.isGathering &&
        gathered.finders.isEmpty &&
        !gathered.gaps.values.contains(LinkGap.stopped);
    if (isNobodyThere) return null;
    final ranked = rankLinks(
      gathered.links,
      title: loaded.item.title,
      year: loaded.item.year,
      heights: await order,
    );
    return [
      for (final link in ranked)
        ?link.toStreamResult(languageName: languageName()),
    ];
  } finally {
    limit.cancel();
    finders.cancel();
  }
};

/// Whether [calls] has an add-on or a scraper to ask, or doesn't know yet.
bool _hasSources(SourcesCalls calls) =>
    const [ExtensionSystem.stremio, ExtensionSystem.nuvio].any(
      (system) =>
          calls.untilReady(system) != null || calls.countFor(system) > 0,
    );

/// The app's [LinkFinder].
@Riverpod(keepAlive: true)
LinkFinder linkFinder(Ref ref) => AppLinkFinder(
  providers: (isEnough, within) => providersOnceKnown(ref, isEnough, within),
  ofProvider: providerLinksOf(
    skyStream: () => ref.read(skyStreamRuntimeProvider),
    cloudStream: () => ref.read(cloudStreamRuntimeProvider),
  ),
  ofAddons: addonLinksOf(
    meta: addonMetaOf(() => ref.read(stremioRuntimeProvider)),
    calls: () => ref.read(sourcesCallsProvider),
    languageName: () => ref.read(subtitleLanguageNameProvider),
    heights: () => ref.read(heightOrderProvider)(),
  ),
  ofDebrid:
      (
        madeFrom, {
        required isEpisode,
        required wantsSeason,
        required isSent,
        required isAsked,
        required scope,
      }) => ref
          .read(debridServiceProvider)
          .unrestrictForDownload(
            madeFrom.magnet,
            fileName: madeFrom.filename,
            isEpisode: isEpisode,
            wantsSeason: wantsSeason,
            isSent: isSent,
            isAsked: isAsked,
            scope: scope,
          ),
  addonBy: (it) =>
      stremioAddonByRef(ref.read(stremioRuntimeProvider).enabledAddons, it)?.id,
  // One of its own for each search. The player's keeps what it has found for the
  // next episode, which a search throws away, and a person's Play ends every
  // search ahead there.
  episodeLinks: () => _hasSources(ref.read(sourcesCallsProvider))
      ? EpisodeLinkFinder(ref.read)
      : null,
  check: ref.watch(linkCheckProvider),
  sites: const DownloadSites(),
  isOnline: () => isInternetThere(ref.read(skyDioProvider)),
  choice: ref.watch(streamChoiceProvider),
);

/// The [ProvidersOnceKnown] of the app.
@visibleForTesting
Future<SearchableProviders?> providersOnceKnown(
  Ref ref,
  bool Function(SearchableProviders? providers) isEnough,
  Duration within,
) async {
  final known = Completer<SearchableProviders?>();
  final listening = ref.listen(searchableProvidersProvider, (_, now) {
    if (!known.isCompleted && isEnough(now.value)) known.complete(now.value);
  }, fireImmediately: true);
  try {
    return await known.future.timeout(
      within,
      onTimeout: () => ref.mounted ? listening.read().value : null,
    );
  } finally {
    listening.close();
  }
}
