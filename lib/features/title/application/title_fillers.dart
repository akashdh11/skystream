import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show MultimediaContentType, TitleTarget;
import 'package:sky_data/sky_data.dart' show FillerList;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show startupTimelineProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/title_facts.dart' show SeasonFacts;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListOrigin, LoadedTitle, SavedOrigin;
import 'package:skystream/common/extensions/titles_for_all.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart'
    show TmdbAddition;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, fillerClientProvider;
import 'package:skystream/common/metadata/title_ids.dart'
    show aniListIdIn, sentImdbIdOf;
import 'package:skystream/common/playback/filler_marks.dart';
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/common/search/title_closeness.dart' show seasonIn;
import 'package:skystream/common/tracking/anime_id_lookup.dart'
    show malIdLookupProvider;
import 'package:skystream/features/title/application/title_addition.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/domain/filler_fit.dart';

part 'title_fillers.g.dart';

/// How long after the app's start nothing is asked for here: a slow device has other
/// things to do.
const Duration _startLasts = Duration(seconds: 10);

/// Which episodes of one page's title are filler or a recap (batch 2, part D): none
/// for a title that is no anime, for one for adults or of an extension that brings
/// those or has said nothing of it (4G-R1), and until somebody knows.
///
/// MyAnimeList is asked first, by the id that the title has or that its other ids
/// lead to, then animefillerlist.com by its name, each once, and only while a season
/// is here that no list has fitted yet (`filler_fit.dart`). The client keeps their
/// answers for weeks.
///
/// The page is whole without it: nothing waits, and what fails says nothing. It goes on
/// asking under the player, which wants to know which episode comes next: the marks
/// lie in [OpenFillerMarks] for that until the page goes.
@Riverpod(retry: neverRetry)
class TitleFillers extends _$TitleFillers {
  /// What came so far, in the order it counts.
  final _lists = <FillerList>[];

  /// The ways that were tried ([_ways]).
  final _tried = <String>{};

  bool _isAsking = false;
  late CancelToken _token;
  late OpenFillerMarks _open;

  @override
  FillerMarks build(TitleTarget target, Object routeKey) {
    final token = _token = CancelToken();
    final open = _open = ref.watch(openFillerMarksProvider);
    ref
      ..listen(titleSeasonsProvider(target, routeKey), (_, _) => _look())
      ..listen(
        titleAdditionProvider(
          target,
          routeKey,
        ).select((added) => added.addition),
        (_, _) => _look(),
      )
      ..onDispose(() {
        token.cancel();
        if (_url case final url?) open.remove(url, _shown);
      });
    unawaited(
      // Nothing is shown before this has been built.
      Future<void>.value().then((_) {
        if (!token.isCancelled) _look();
      }),
    );
    return _shown;
  }

  /// What is shown, and the address of the title it is of.
  FillerMarks _shown = FillerMarks.none;
  String? _url;

  /// The title with its seasons, where it can have such episodes at all.
  TitleSeasonsState? get _seasons {
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    return seasons != null &&
            seasons.kind == TitleKind.series &&
            seasons.title.origin is! SavedOrigin &&
            seasons.here.keys.any((number) => number > 0) &&
            seemsForAll(seasons.title) &&
            _isAnime(seasons.title, _added)
        ? seasons
        : null;
  }

  TmdbAddition? get _added =>
      ref.read(titleAdditionProvider(target, routeKey)).addition;

  /// Shows what is known of the seasons that are here, and asks on where that isn't
  /// all.
  void _look() {
    final seasons = _seasons;
    if (seasons == null) return;
    if (!_show(seasons) && !_isAsking) unawaited(_ask(seasons.title));
  }

  /// Whether every season that is here has been fitted by now.
  bool _show(TitleSeasonsState seasons) {
    final counts = {
      for (final facts in seasons.title.facts?.seasons ?? const <SeasonFacts>[])
        facts.number: ?facts.episodeCount,
    };
    final now = clock.now();
    final known = <int, SeasonFillers>{};
    for (final list in _lists) {
      for (final MapEntry(key: number, value: marks) in fillersIn(
        list,
        here: seasons.here,
        counts: counts,
        now: now,
      ).entries) {
        known.putIfAbsent(number, () => marks);
      }
    }
    final marks = FillerMarks({for (final season in known.values) ...season});
    if (marks != _shown) {
      _shown = marks;
      _open.put(_url = seasons.title.item.url, marks);
      state = marks;
    }
    return seasons.here.keys.every(
      (number) => number < 1 || known.containsKey(number),
    );
  }

  Future<void> _ask(LoadedTitle title) async {
    final token = _token;
    _isAsking = true;
    try {
      if (!await isForAll(title, ref.read(adultCheckProvider))) return;
      if (!await _isStartOver(token)) return;
      while (!token.isCancelled) {
        // Meanwhile a season may have landed, or an id.
        final seasons = _seasons;
        if (seasons == null || _show(seasons)) return;
        final way = _ways(seasons.title).entries
            .where((way) => _tried.add(way.key))
            .firstOrNull;
        if (way == null) return;
        final list = await _quietly(() => way.value(token));
        if (list != null && list.kinds.isNotEmpty) _lists.add(list);
      }
    } on Object {
      // Whether the title is for everybody can't be told: then it isn't.
    } finally {
      _isAsking = false;
    }
  }

  /// The ways to a list, the surest first, by a name for each.
  Map<String, Future<FillerList?> Function(CancelToken token)> _ways(
    LoadedTitle title,
  ) {
    final item = title.item;
    final malId = int.tryParse(item.syncData?['mal'] ?? '');
    final aniListId = switch (title.origin) {
      AniListOrigin(:final id) => id,
      _ => aniListIdIn(item),
    };
    // What a show's own id leads to is its first season's, or the whole show's.
    final isLater = switch (seasonIn(item.title)) {
      (:final season, :final part)? => season != 1 || part != null,
      null => false,
    };
    final imdbId = isLater ? null : sentImdbIdOf(item) ?? _added?.ids.imdbId;
    final name = showNameInAddress(item.title);

    Future<FillerList?> ofMal(int? id, CancelToken token) async =>
        id == null || token.isCancelled
        ? null
        : ref.read(fillerClientProvider).ofMyAnimeList(id, cancelToken: token);
    return {
      if (malId != null) 'mal': (token) => ofMal(malId, token),
      if (aniListId != null)
        'anilist': (token) async => ofMal(
          (await ref
                  .read(aniListClientProvider)
                  .mapping(aniListId, cancelToken: token))
              .malId,
          token,
        ),
      if (imdbId != null)
        'imdb $imdbId': (token) async =>
            ofMal(await ref.read(malIdLookupProvider)(imdbId), token),
      if (name != null)
        'name': (token) =>
            ref.read(fillerClientProvider).ofShow(name, cancelToken: token),
    };
  }

  /// Waits until the app's start is over; whether the page is still there then.
  Future<bool> _isStartOver(CancelToken token) async {
    final Duration sinceStart;
    try {
      sinceStart = ref.read(startupTimelineProvider).elapsed;
    } on Object {
      // Nobody measures a start: a test.
      return !token.isCancelled;
    }
    if (sinceStart < _startLasts) {
      await Future<void>.delayed(_startLasts - sinceStart);
    }
    return !token.isCancelled;
  }

  static Future<T?> _quietly<T>(Future<T?> Function() work) async {
    try {
      return await work();
    } on Object {
      return null;
    }
  }
}

/// Whether [title] can be an anime: its source says so, or it is a Japanese series, as
/// TMDB has them.
bool _isAnime(LoadedTitle title, TmdbAddition? added) =>
    title.item.contentType == MultimediaContentType.anime ||
    aniListIdIn(title.item) != null ||
    title.item.syncData?['mal'] != null ||
    (title.facts?.originalLanguage ?? added?.facts.originalLanguage) == 'ja';
