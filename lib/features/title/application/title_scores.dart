import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/title/application/title_addition.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/domain/episode_scores.dart';

part 'title_scores.g.dart';

/// TMDB's scores for the episodes of the season that one page has open, by their
/// number, where they came without one (batch 2, part C): none for TMDB's own titles
/// and AniList's, until TMDB is known to have this very title ([TitleAddition], which
/// asks for no title for adults), and where its season isn't surely the same.
///
/// A season is asked for once, with one request, when it is the open one. The page is
/// whole without it: nothing waits, and what fails says nothing and isn't asked again.
///
/// The page holds this. While another page or the player lies over it nothing is
/// asked: what runs ends, and is asked again on the way back.
@Riverpod(retry: neverRetry)
class TitleScores extends _$TitleScores {
  /// The title that [_known] is of.
  LoadedTitle? _title;

  /// What came of each season that was asked for: none of one that failed.
  final _known = <int, EpisodeScores>{};

  @override
  EpisodeScores build(TitleTarget target, Object routeKey) {
    final added = ref.watch(
      titleAdditionProvider(target, routeKey).select((added) => added.addition),
    );
    final seasons = ref.watch(titleSeasonsProvider(target, routeKey));
    final open = ref.watch(
      titleShelfProvider(target, routeKey).select((shelf) => shelf?.season),
    );
    if (!identical(seasons?.title, _title)) {
      _title = seasons?.title;
      _known.clear();
    }
    if (seasons == null || added == null || open == null) return const {};
    if (_known[open] case final known?) return known;
    final own = seasons.here[open];
    final tmdbId = added.ids.tmdbId;
    final season = scoredSeasonOf(seasons.title, open, seasons.here, added);
    if (own == null || tmdbId == null || season == null) return const {};
    var scope = CallScope();

    Future<void> ask() async {
      final asked = scope;
      // A provider can't be read yet where a page comes back.
      await null;
      if (asked.isCancelled || !ref.mounted) return;
      var scores = const <int, double>{};
      try {
        final theirs = await ref
            .read(titleServiceProvider)
            .tmdbSeason(tmdbId, season, scope: asked);
        scores = scoresIn(own, theirs, now: clock.now());
      } on Object {
        // The cards stay as they are. TMDB's client logs why.
      }
      if (asked.isCancelled || !ref.mounted) return;
      state = _known[open] = scores;
    }

    ref
      ..onCancel(() => scope.cancel())
      ..onResume(() {
        if (_known.containsKey(open) || !scope.isCancelled) return;
        scope = CallScope();
        unawaited(ask());
      })
      ..onDispose(() => scope.cancel());
    unawaited(ask());
    return const {};
  }
}
