/// Where a title that another device named is on this one: a watch party's in each
/// viewer's own extensions, and what a phone hands to the TV.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchFanOut, SearchSection, SearchSectionStatus, SearchTitleFilter;
import 'package:skystream/common/extensions/search_sources.dart'
    show SearchHit, searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/titles_for_all.dart';
import 'package:skystream/common/search/title_closeness.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'shared_title_finder.g.dart';

/// A title as this device has it, loaded, and what is to be played of it.
@immutable
final class FoundTitle {
  const FoundTitle(this.target, this.request, {this.opensByItself = true});

  final TitleTarget target;

  /// The title, and the episode or null for one thing to play.
  final SourcesRequest request;

  /// False where the title, its extension or its add-on says that it is for adults,
  /// or where the extension can't be asked. What somebody else's device names isn't
  /// the viewer's own press: such a page may open, and nothing on it plays by itself.
  final bool opensByItself;

  /// What its page is opened with to play exactly this (`TitleSeed.isAsked`). The
  /// numbers are those the episode has here: a site can list each season as a title
  /// of its own.
  TitleSeed get seed {
    final item = request.title.item;
    final played = request.playedEpisode;
    return TitleSeed(
      BrowseItem(
        title: item.title,
        target: target,
        posterUrl: item.posterUrl,
        backdropUrl: item.bannerUrl,
        type: item.contentType,
        year: item.year,
      ),
      episode: played == null || !played.hasNumber
          ? null
          : (season: played.season, episode: played.episode),
      isAsked: true,
      tmdbId: item.tmdbId,
      imdbId: item.imdbId,
    );
  }

  @override
  String toString() => 'FoundTitle($request)';
}

@Riverpod(keepAlive: true)
SharedTitleFinder sharedTitleFinder(Ref ref) => SharedTitleFinder(ref);

/// Finds a [SharedTitle] among what the viewer has on:
///
/// 1. where it was started from, if the same extension is on here: the very title by
///    its mark, else the one of its name; or by the id that Stremio's add-ons share;
/// 2. a little later, or once that has failed, with every other provider of
///    SkyStream and CloudStream, by its name and then by its original one.
///
/// The first that has it wins, loaded, with the film or the episode in it. It is
/// never a namesake, as far as names, years and ids tell, and never another episode:
/// then there is none. Nothing is opened and nothing played.
interface class SharedTitleFinder {
  const SharedTitleFinder(this._ref);

  final Ref _ref;

  /// How long the extension it was started from is asked alone.
  static const Duration headStart = Duration(seconds: 4);

  /// Null where nobody has it within [limit], or once [under] is cancelled.
  Future<FoundTitle?> find(
    SharedTitle what, {
    CallScope? under,
    Duration limit = const Duration(seconds: 30),
  }) async {
    final scope = CallScope(parent: under);
    final timer = Timer(limit, scope.cancel);
    // The list of who can be asked stands still while nobody listens to it, and
    // what changed meanwhile comes with the next turn.
    final listening = _ref.listen(searchableProvidersProvider, (_, _) {});
    try {
      await Future<void>.delayed(Duration.zero);
      return await Future.any([
        _Find(_ref, what, scope).go(),
        scope.whenCancelled.then((_) => null),
      ]);
    } finally {
      timer.cancel();
      listening.close();
      scope.cancel();
    }
  }
}

/// One search.
final class _Find {
  _Find(this.ref, this.what, this.scope);

  final Ref ref;
  final SharedTitle what;
  final CallScope scope;

  /// Loads at one time, and titles of one provider that are looked into: each is a
  /// site's page.
  static const int _loadsAtOnce = 2, _ofOneProvider = 2;

  bool get isFilm => what.isFilm;

  /// Its name without what a site writes round it.
  late final String name = switch (bareNameOf(what.name, isFilm: isFilm)) {
    '' => what.name,
    final bare => bare,
  };

  late final names = TitleNames(
    name,
    others: [what.name, ?what.originalName],
    isFilm: isFilm,
  );

  /// The season its own title names, where its provider lists each by itself.
  late final _named = isFilm ? null : seasonIn(what.name);

  /// The season to look for elsewhere.
  int get season => switch (_named?.season) {
    final named? when named > 1 && (what.season ?? 1) <= 1 => named,
    _ => what.season ?? 1,
  };

  Future<FoundTitle?> go() async {
    final own = _own();
    if (own != null) {
      final first = await Future.any([
        own,
        Future<FoundTitle?>.delayed(SharedTitleFinder.headStart),
      ]);
      if (first != null) return first;
    }
    if (scope.isCancelled) return null;
    return _firstOf([?own, _others()]);
  }

  /// The first of [asks] that has it, or null once none has.
  static Future<FoundTitle?> _firstOf(List<Future<FoundTitle?>> asks) {
    final first = Completer<FoundTitle?>();
    var open = asks.length;
    for (final ask in asks) {
      unawaited(
        ask.then((found) {
          open--;
          if (first.isCompleted || (found == null && open > 0)) return;
          first.complete(found);
        }),
      );
    }
    return first.future;
  }

  // -- Where it was started from ----------------------------------------------

  Future<FoundTitle?>? _own() {
    if (what.stremio case (:final type, :final id)?) {
      return _load(StremioTitle(type, id, name: what.name), isTheOne: true);
    }
    final plugin = what.plugin;
    if (plugin == null) return null;
    return _ask(
      what.name,
      whom: (view) => [?view.entryFor(plugin, provider: what.provider)],
      pick: (hits) {
        final marked = hits.where(_isMarked).take(1).toList();
        return marked.isEmpty ? _close(hits) : marked;
      },
    );
  }

  bool _isMarked(SearchHit hit) => switch (hit.target) {
    ProviderTitle(:final address) =>
      what.mark != null && SharedTitle.markOf(address) == what.mark,
    _ => false,
  };

  // -- Everywhere else --------------------------------------------------------

  Future<FoundTitle?> _others() async {
    // A part of a season is counted in its own way on each site.
    if (_named?.part != null) return null;
    final first = withoutSeason(name, isFilm: isFilm);
    final second = what.originalName;
    for (final by in [
      first,
      if (second != null && isOtherLatinName(second, than: first))
        withoutSeason(second, isFilm: isFilm),
    ]) {
      final found = await _ask(
        by,
        whom: (view) => titleProvidersIn(view).where(
          (entry) =>
              what.plugin == null ||
              entry.plugin != what.plugin ||
              entry.provider != what.provider,
        ),
        pick: _close,
        keep: (query, titles) => closeTitlesFirstOf(query, titles, names),
      );
      if (found != null || scope.isCancelled) return found;
    }
    return null;
  }

  /// Those of one provider's [hits] that can be it, the likeliest first.
  List<SearchHit> _close(List<SearchHit> hits) {
    if (isFilm) {
      final films = hits.where(_mayBeAFilm).toList();
      final at = surelyTheFilm(
        [for (final hit in films) (title: hit.title, year: hit.year, from: '')],
        names,
        year: what.year,
      );
      return at == null ? const [] : [films[at]];
    }
    final shows = [
      for (final hit in hits)
        if (hit.type != MultimediaContentType.movie &&
            hit.type != MultimediaContentType.livestream &&
            isCloseTitle(hit.title, names: names) &&
            _hasTheSeason(hit.title))
          hit,
    ];
    bool isOfTheYear(SearchHit hit) =>
        hit.year != null && hit.year == what.year;
    return [
      ...shows.where(isOfTheYear),
      ...shows.where((hit) => !isOfTheYear(hit)),
    ].take(_ofOneProvider).toList();
  }

  static bool _mayBeAFilm(SearchHit hit) => switch (hit.type) {
    MultimediaContentType.movie || MultimediaContentType.other || null => true,
    _ => false,
  };

  bool _hasTheSeason(String title) => switch (seasonIn(title)) {
    null => true,
    (season: final its, part: null) => its == season,
    _ => false,
  };

  // -- Asking -----------------------------------------------------------------

  /// Searches [whom] by [query], and looks into what [pick] takes of each answer.
  /// Whoever is still starting is waited for.
  Future<FoundTitle?> _ask(
    String query, {
    required Iterable<SearchableProvider> Function(SearchableProviders view)
    whom,
    required List<SearchHit> Function(List<SearchHit> hits) pick,
    SearchTitleFilter? keep,
  }) {
    final done = Completer<FoundTitle?>();
    final heard = <String>{};
    final waiting = <SearchHit>[];
    var open = 0;
    var isSearching = true;
    SearchFanOut? fanOut;
    ProviderSubscription<AsyncValue<SearchableProviders>>? views;

    void end(FoundTitle? found) {
      if (done.isCompleted) return;
      done.complete(found);
      views?.close();
      fanOut?.cancel();
    }

    void goOn() {
      while (!done.isCompleted && open < _loadsAtOnce && waiting.isNotEmpty) {
        open++;
        final hit = waiting.removeAt(0);
        unawaited(
          _load(
            hit.target,
            seasonOfTitle: seasonIn(hit.title)?.season,
            isTheOne: _isMarked(hit),
          ).then((found) {
            open--;
            found == null ? goOn() : end(found);
          }),
        );
      }
      if (!isSearching && open == 0 && waiting.isEmpty) end(null);
    }

    void hear(List<SearchSection> sections) {
      if (done.isCompleted) return;
      isSearching = false;
      for (final section in sections) {
        if (section.status == SearchSectionStatus.searching) {
          isSearching = true;
        } else if (heard.add(section.provider.id)) {
          waiting.addAll(pick(section.hits));
        }
      }
      goOn();
    }

    void take(AsyncValue<SearchableProviders> now) {
      // One that is being read again still has what it was.
      if (now.isLoading) return;
      final view = now.value;
      if (view == null) return end(null);
      final asked = SearchableProviders(whom(view).toList());
      if (fanOut case final running?) return running.update(asked);
      final started = fanOut = SearchFanOut(
        query: query,
        providers: asked,
        sources: ref.read(searchSourcesProvider),
        scheduler: ref.read(extensionSchedulerProvider),
        onChange: hear,
        keep: keep,
        parent: scope,
      );
      hear(started.sections);
    }

    views = ref.listen(
      searchableProvidersProvider,
      (_, now) => take(now),
      fireImmediately: true,
    );
    if (done.isCompleted) views.close();
    unawaited(scope.whenCancelled.then((_) => end(null)));
    return done.future;
  }

  /// The title at [target], if it is there with what is asked for.
  Future<FoundTitle?> _load(
    TitleTarget target, {
    int? seasonOfTitle,
    bool isTheOne = false,
  }) async {
    try {
      final service = ref.read(titleServiceProvider);
      final view = await ref.read(searchableProvidersProvider.future);
      if (scope.isCancelled) return null;
      final ready = switch (service.resolve(target, view)) {
        final ResolutionReady ready => ready,
        // Some add-on is still starting; those that are there may have it.
        ResolutionWaiting() when target is StremioTitle =>
          const ResolutionReady(),
        _ => null,
      };
      if (ready == null) return null;
      final title = await service.load(target, ready, scope: scope);
      if (title == null || scope.isCancelled) return null;
      final request = _requestIn(
        title,
        seasonOfTitle: seasonOfTitle,
        isTheOne: isTheOne,
      );
      if (request == null) return null;
      final opensByItself = await _isForAll(title);
      if (scope.isCancelled) return null;
      return FoundTitle(target, request, opensByItself: opensByItself);
    } on Object catch (error) {
      if (!scope.isCancelled) {
        talker.info('Shared title: one did not load (${error.runtimeType})');
      }
      return null;
    }
  }

  Future<bool> _isForAll(LoadedTitle title) async {
    try {
      return await isForAll(title, ref.read(adultCheckProvider));
    } on Object {
      return false;
    }
  }

  // -- What is in it ----------------------------------------------------------

  /// What is asked for as [title] has it, or null where it hasn't.
  SourcesRequest? _requestIn(
    LoadedTitle title, {
    int? seasonOfTitle,
    required bool isTheOne,
  }) {
    final item = title.item;
    if (item.comingSoon || (!isTheOne && _isAnother(item))) return null;
    final whole = SourcesRequest(title: title);
    switch (titleKindOf(title)) {
      case TitleKind.live:
        return null;
      case TitleKind.film:
        if (isFilm) return whole;
        final only = whole.playedEpisode;
        return only != null &&
                _episodeIn([only], title, seasonOfTitle, isTheOne) != null
            ? whole
            : null;
      case TitleKind.series:
        if (isFilm) return null;
        final episode = _episodeIn(
          item.episodes ?? const [],
          title,
          seasonOfTitle,
          isTheOne,
        );
        return episode == null
            ? null
            : SourcesRequest(title: title, episode: episode);
    }
  }

  /// Whether the ids or, for a film, the years say that [item] is another title.
  bool _isAnother(MultimediaItem item) {
    bool differ(Object? a, Object? b) => a != null && b != null && a != b;
    if (differ(item.tmdbId, what.tmdbId) || differ(item.imdbId, what.imdbId)) {
      return true;
    }
    final (its, year) = (item.year, what.year);
    return isFilm && its != null && year != null && (its - year).abs() > 1;
  }

  Episode? _episodeIn(
    List<Episode> episodes,
    LoadedTitle title,
    int? seasonOfTitle,
    bool isTheOne,
  ) {
    final number = what.episode;
    final asked = isTheOne ? what.season ?? 1 : season;
    // Beside others a season 0 of Stremio's holds the Specials. A provider's is a
    // season it gave no number.
    final hasSpecials =
        title.origin is StremioOrigin &&
        episodes.any((episode) => episode.season > 0);
    bool isInTheSeason(Episode episode) => switch (episode.season) {
      final its when its > 0 =>
        its == asked || (its == 1 && seasonOfTitle == asked),
      _ =>
        hasSpecials
            ? asked == 0
            : asked == 1 || (asked > 0 && seasonOfTitle == asked),
    };
    final its = episodes.where(
      number == null
          ? (episode) => _isCalledSo(episode)
          : (episode) =>
                episode.hasNumber &&
                episode.episode == number &&
                isInTheSeason(episode),
    );
    // Two of one name can't be told apart but by a number.
    if (number == null && !isTheOne && its.length > 1) return null;
    return its.where((episode) => episode.dubStatus == what.dub).firstOrNull ??
        its.firstOrNull;
  }

  bool _isCalledSo(Episode episode) {
    final called = what.episodeName;
    return called != null &&
        lineFromOutside(episode.name, most: 300).toLowerCase() ==
            called.toLowerCase();
  }
}
