import 'dart:async' show Timer, scheduleMicrotask, unawaited;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionSystem,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart' show StremioStreamRequest;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show LinkGap, LinkGatherer, nuvioGapOf;
import 'package:skystream/common/extensions/own_links.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider, titleProvidersIn;
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources, AniListOrigin, TmdbOrigin;
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_finders.g.dart';

/// Who could find the direct links of a page's title: how many of Stremio's
/// add-ons and of Nuvio's scrapers are on and say that they have links for such a
/// title.
@immutable
final class LinkFinders {
  const LinkFinders({
    this.addons = 0,
    this.scrapers = 0,
    this.addonsOn = FindersOn.none,
    this.scrapersOn = FindersOn.none,
    this.providersOn = FindersOn.none,
    this.isStarting = false,
    this.isAwaited = false,
    this.hasPlace = false,
  });

  final int addons;
  final int scrapers;

  /// What those that are on can be asked for, the ones too that have nothing for
  /// such a title.
  final FindersOn addonsOn, scrapersOn;

  /// The same of those who have titles of their own. [FindersOn.none] too while
  /// it isn't known.
  final FindersOn providersOn;

  /// Whether one of the two doesn't know yet what is installed.
  final bool isStarting;

  /// Whether the page waits for that one before it says who is on.
  final bool isAwaited;

  /// Whether the page keeps a place for them ([directLinks]).
  final bool hasPlace;

  bool get isOn => addons > 0 || scrapers > 0;

  /// Whether links may be found: an ask waits for a system that is starting.
  bool get mayFind => isOn || isStarting;

  /// Whether the person has switched off those who could have the title: their
  /// providers, or where they have none, all their add-ons and scrapers.
  bool get areOff {
    final others = {addonsOn, scrapersOn};
    return !isStarting &&
        !others.contains(FindersOn.links) &&
        (providersOn == FindersOn.off ||
            providersOn == FindersOn.none &&
                others.contains(FindersOn.off) &&
                !others.contains(FindersOn.lists));
  }

  @override
  bool operator ==(Object other) =>
      other is LinkFinders &&
      other.addons == addons &&
      other.scrapers == scrapers &&
      other.addonsOn == addonsOn &&
      other.scrapersOn == scrapersOn &&
      other.providersOn == providersOn &&
      other.isStarting == isStarting &&
      other.isAwaited == isAwaited &&
      other.hasPlace == hasPlace;

  @override
  int get hashCode => Object.hash(
    addons,
    scrapers,
    addonsOn,
    scrapersOn,
    providersOn,
    isStarting,
    isAwaited,
    hasPlace,
  );

  @override
  String toString() =>
      'LinkFinders($addons add-ons, $scrapers scrapers'
      '${isStarting ? ', starting' : ''}${hasPlace ? ', a place' : ''})';
}

/// The [LinkFinders] of one page's title, as they are switched on and off. It asks
/// nobody.
///
/// Its place on the page is there from the first frame or not at all, since the
/// sources beside it would give way, and the episodes under it. Just after the app
/// has started nobody knows yet who is on: the place is kept then, for
/// [startLimit] at most. One that turns up later has its place once the page is
/// come back to, as from Settings, where it was switched on.
///
/// Where nobody else can have the title no source stands beside it, and without
/// it the page would say that there is none. So it is kept as long as an ask
/// waits for a system ([LinkGatherer.startLimit]), and comes at any time.
@riverpod
class TitleFinders extends _$TitleFinders {
  static const Duration startLimit = Duration(seconds: 2);

  /// Whether the place may still come: as the page opens, and as it is come back
  /// to.
  bool _mayGetPlace = true;

  bool _hasPlace = false;

  /// Whether [startLimit] is over, and that of an ask.
  bool _isLate = false, _isOver = false;
  Timer? _limit;

  late SourcesCalls _calls;
  late _Asks _asks;

  @override
  LinkFinders build(TitleTarget target, Object routeKey) {
    if (ref.read(safeStartDecisionProvider).skipExtensions) {
      return const LinkFinders();
    }
    _calls = ref.watch(sourcesCallsProvider);
    _asks = ref.watch(
      titleLoadProvider(
        target,
        routeKey,
      ).select((load) => _asksOf(target, load)),
    );
    final changes = _calls.registriesChanged.listen((_) => _lookAgain());
    ref
      ..listen(
        searchableProvidersProvider.select(providersOnIn),
        (_, _) => _lookAgain(),
      )
      ..onDispose(() {
        unawaited(changes.cancel());
        _limit?.cancel();
        _limit = null;
      })
      // The state may not change in here.
      ..onResume(
        () => scheduleMicrotask(() {
          _mayGetPlace = true;
          _lookAgain();
        }),
      );
    return _look();
  }

  void _lookAgain() {
    if (ref.mounted) state = _look();
  }

  /// Ends the wait, whenever it began: the last provider can go while the page is
  /// open, too.
  void _startLimit() => _limit ??= Timer(startLimit, () {
    _isLate = true;
    _limit = Timer(LinkGatherer.startLimit - startLimit, () {
      _isOver = true;
      _lookAgain();
    });
    _lookAgain();
  });

  LinkFinders _look() {
    final calls = _calls;
    final (:kind, :stremio) = _asks;
    final int addons, scrapers;
    if (stremio == null) {
      addons = calls.countFor(ExtensionSystem.stremio, kind: kind);
      scrapers = calls.countFor(ExtensionSystem.nuvio, kind: kind);
    } else {
      final (:type, :id, :imdbId, :tmdbId) = stremio;
      addons = ref
          .read(ownLinksProvider)
          .countFor(
            StremioStreamRequest(
              type: type,
              contentId: id,
              imdbId: imdbId,
              tmdbId: tmdbId,
            ),
          );
      // Scrapers go by TMDB's ids, and look an IMDb id up with a key.
      scrapers =
          kind != null && (tmdbId != null || imdbId != null && calls.hasTmdbKey)
          ? calls.countFor(ExtensionSystem.nuvio, kind: kind)
          : 0;
    }
    final isStarting =
        calls.untilReady(ExtensionSystem.stremio) != null ||
        calls.untilReady(ExtensionSystem.nuvio) != null;
    final providersOn = providersOnIn(ref.read(searchableProvidersProvider));
    final isAlone = providersOn != null && providersOn != FindersOn.links;
    final isAwaited = isStarting && !(isAlone ? _isOver : _isLate);
    if (isAwaited) _startLimit();
    _hasPlace =
        (addons + scrapers > 0 || isAwaited) &&
        (_hasPlace || _mayGetPlace || isAlone);
    _mayGetPlace = false;
    return LinkFinders(
      addons: addons,
      scrapers: scrapers,
      addonsOn: calls.findersOn(ExtensionSystem.stremio),
      scrapersOn: calls.findersOn(ExtensionSystem.nuvio),
      providersOn: providersOn ?? FindersOn.none,
      isStarting: isStarting,
      isAwaited: isAwaited,
      hasPlace: _hasPlace,
    );
  }
}

/// What the providers that are on can be asked for, or null while it isn't known.
FindersOn? providersOnIn(AsyncValue<SearchableProviders> providers) {
  final view = providers.value;
  if (view == null) return null;
  bool hasTitles(ExtensionSystem system) =>
      system == ExtensionSystem.skystream ||
      system == ExtensionSystem.cloudstream;
  return titleProvidersIn(view).isNotEmpty
      ? FindersOn.links
      : view.providers.any((provider) => hasTitles(provider.system))
      ? FindersOn.lists
      : view.offIn.any(hasTitles)
      ? FindersOn.off
      : FindersOn.none;
}

/// Whether it is known that nobody is on who has titles of its own.
bool _hasNoProvider(AsyncValue<SearchableProviders> view) =>
    switch (providersOnIn(view)) {
      null || FindersOn.links => false,
      _ => true,
    };

/// What a title is asked for by: its [kind], and a Stremio title's own ids. They
/// are its target's until it has loaded. The kind is for the scrapers, so it is
/// null for what they can't be asked for.
typedef _Asks = ({
  TmdbKind? kind,
  ({String type, String id, String? imdbId, int? tmdbId})? stremio,
});

String? _given(String? id) => id == null || id.trim().isEmpty ? null : id;

_Asks _asksOf(TitleTarget target, TitleViewState load) {
  if (target is! StremioTitle) {
    return (kind: _kindOf(target, load), stremio: null);
  }
  final loaded = load is TitleLoaded ? load.title : null;
  final item = loaded?.item;
  final StremioTitle(:type, :id) = target;
  return (
    kind: loaded != null
        ? nuvioGapOf(loaded.item, null) == LinkGap.notHandled
              ? null
              : stremioTmdbKindOf(loaded)
        : switch (type) {
            'movie' => TmdbKind.movie,
            'series' => TmdbKind.tv,
            _ => null,
          },
    stremio: (
      type: item?.addonType ?? type,
      id: id,
      imdbId: _given(item?.imdbId) ?? (id.startsWith('tt') ? id : null),
      tmdbId: item?.tmdbId,
    ),
  );
}

/// What the title is: by its address, else once it has loaded, else null.
TmdbKind? _kindOf(TitleTarget target, TitleViewState load) => switch (target) {
  TmdbTitle(:final kind) => kind,
  _ => switch (load) {
    TitleLoaded(title: final it) => switch (it.origin) {
      TmdbOrigin(:final kind) => kind,
      _ => null,
    },
    _ => null,
  },
};

/// What stands for the direct links of a TMDB or an AniList title, after its
/// Available Sources (plan 4D, 4D-R8).
sealed class DirectLinks {
  const DirectLinks();
}

/// Its place, empty and still: it isn't known yet what comes there.
final class DirectLinksPlace extends DirectLinks {
  const DirectLinksPlace();
}

/// The card: who would be asked, and what its button does.
@immutable
final class DirectLinksCard extends DirectLinks {
  const DirectLinksCard({
    required this.addons,
    required this.scrapers,
    required this.ask,
  });

  final int addons;
  final int scrapers;
  final DirectLinksAsk ask;

  @override
  bool operator ==(Object other) =>
      other is DirectLinksCard &&
      other.addons == addons &&
      other.scrapers == scrapers &&
      other.ask == ask;

  @override
  int get hashCode => Object.hash(addons, scrapers, ask);
}

/// What the card's button does. A Stremio title has no such card: its page has
/// "Search add-ons" beside Play. A page with nothing but the card has both.
enum DirectLinksAsk {
  /// Looks for the film's links.
  film,

  /// Asks for the episode first.
  episode,
}

/// Why this title has no direct links, although somebody is on who looks for them.
@immutable
final class DirectLinksMissing extends DirectLinks {
  const DirectLinksMissing(this.why, {this.asksForKey = false});

  final AniListNoSources why;

  /// Whether a TMDB key would help, and the page asks for one nowhere else: it
  /// has the title's details, which came from AniList.
  final bool asksForKey;

  @override
  bool operator ==(Object other) =>
      other is DirectLinksMissing &&
      other.why == why &&
      other.asksForKey == asksForKey;

  @override
  int get hashCode => Object.hash(DirectLinksMissing, why, asksForKey);
}

/// What stands for the direct links of one page's title, or null for nothing:
/// nobody is on who looks for them, or nothing is known to look for.
@riverpod
DirectLinks? directLinks(Ref ref, TitleTarget target, Object routeKey) {
  final finders = ref.watch(titleFindersProvider(target, routeKey));
  if (!finders.hasPlace) return null;
  final load = ref.watch(titleLoadProvider(target, routeKey));
  // Without the title nobody is asked for it.
  if (load case TitleLoaded(instead: _?)) return null;
  final why = switch (load) {
    TitleLoaded(title: final it) => switch (it.origin) {
      AniListOrigin(:final why) => why,
      _ => null,
    },
    TitleNeedsTmdbKey(refused: true) => AniListNoSources.tmdbKeyRefused,
    TitleNeedsTmdbKey() => AniListNoSources.needsTmdbKey,
    TitleFailed() when target is TmdbTitle => AniListNoSources.tmdbUnreachable,
    _ => null,
  };
  if (why != null) {
    return DirectLinksMissing(
      why,
      asksForKey:
          load is TitleLoaded &&
          (why == AniListNoSources.needsTmdbKey ||
              why == AniListNoSources.tmdbKeyRefused),
    );
  }
  if (load is! TitleLoading && load is! TitleWaiting && load is! TitleLoaded) {
    return null;
  }
  // An AniList title's links are looked for once it is known which TMDB title it
  // is.
  final kind = _kindOf(target, load);
  if (kind == null || finders.isAwaited) {
    return const DirectLinksPlace();
  }
  return DirectLinksCard(
    addons: finders.addons,
    scrapers: finders.scrapers,
    ask: switch (kind) {
      TmdbKind.movie => DirectLinksAsk.film,
      TmdbKind.tv => DirectLinksAsk.episode,
    },
  );
}

/// Whether sources of a TMDB or an AniList title can come from add-ons and
/// scrapers alone: nobody is on who has titles of its own, and one of those is.
/// The page doesn't say then that no plugin is installed.
///
/// It is known from the page's first frame, but for one that opens as the app
/// starts. What comes of the title changes it in one case: an AniList title turns
/// out to be a film or a series, and whoever is on has only the other.
@riverpod
bool onlyDirectLinks(Ref ref, TitleTarget target, Object routeKey) =>
    (target is TmdbTitle || target is AniListTitle) &&
    ref.watch(
      titleFindersProvider(
        target,
        routeKey,
      ).select((finders) => finders.hasPlace),
    ) &&
    ref.watch(searchableProvidersProvider.select(_hasNoProvider));

/// Whether the page's main button looks for links at once, as "Search add-ons":
/// a Stremio title's, and one whose sources can come from nowhere else
/// ([onlyDirectLinks]). Else it leads to the title's Available Sources.
@riverpod
bool titleSearchesAddons(Ref ref, TitleTarget target, Object routeKey) =>
    target is StremioTitle ||
    ref.watch(onlyDirectLinksProvider(target, routeKey));
