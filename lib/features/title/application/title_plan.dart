import 'package:clock/clock.dart' show clock;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, TitleTarget;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show AniListOrigin;
import 'package:skystream/common/playback/filler_marks.dart'
    show passedBy, skipFillerSetting;
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/features/title/application/title_fillers.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_watch.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_plan.g.dart';

/// The episode that somebody asked the page for as it opened (`TitleSeed.isAsked`),
/// from another device say, or null. Only until the title is played here: then the
/// history says where it goes on, as ever.
@riverpod
class TitleAsked extends _$TitleAsked {
  late final int _openedAtMs = clock.now().millisecondsSinceEpoch;

  @override
  ({int season, int episode})? build(TitleTarget target, Object routeKey) {
    final openedAtMs = _openedAtMs;
    final seed = ref.watch(
      titleLoadProvider(target, routeKey).select((load) => load.seed),
    );
    if (seed == null || !seed.isAsked) return null;
    final playedAtMs = ref.watch(
      titleWatchProvider(
        target,
        routeKey,
      ).select((watched) => watched?.last?.updatedAtMs),
    );
    return playedAtMs != null && playedAtMs > openedAtMs ? null : seed.episode;
  }
}

/// Whether [request] plays what was [asked] for: that episode, or a film where that
/// is null. A page that somebody asked for one episode never plays another.
bool isWhatWasAsked(
  SourcesRequest request,
  ({int season, int episode})? asked,
) {
  final title = request.title;
  if (asked == null) return titleKindOf(title) != TitleKind.series;
  final played = request.playedEpisode;
  return played != null &&
      played.hasNumber &&
      played.episode == asked.episode &&
      seasonNumberOf(title, played) ==
          seasonNumberOf(
            title,
            Episode(
              name: '',
              url: '',
              season: asked.season,
              episode: asked.episode,
            ),
          );
}

/// What Play plays on one page (plan 4B, Task 4B-2; the rules are
/// `play_plan.dart`'s). Null until the title has loaded and what was watched of
/// it is known.
///
/// It is worked out when a season lands or something was watched, and the time
/// is read then: an episode that airs while the page is open is seen at the
/// next of these.
@riverpod
PlayPlan? titlePlan(Ref ref, TitleTarget target, Object routeKey) {
  final shown = ref.watch(
    titleSeasonsProvider(target, routeKey).select(
      (seasons) => seasons == null
          ? null
          : (
              title: seasons.title,
              kind: seasons.kind,
              numbers: seasons.numbers,
              here: seasons.here,
            ),
    ),
  );
  final card = ref.watch(
    titleLoadProvider(target, routeKey).select((load) => load.seed?.episode),
  );
  final watched = ref.watch(titleWatchProvider(target, routeKey));
  if (shown == null || watched == null) return null;
  // AniList's own details have nothing to play, and the page says why (Ruling
  // 3K-16).
  if (shown.title.origin is AniListOrigin) return const PlayNothing();
  // Nor has a title that isn't out yet.
  if (shown.title.item.comingSoon) return const PlayNothing();
  final fillers = ref.watch(titleFillersProvider(target, routeKey));
  if (!fillers.isEmpty && ref.watch(skipFillerSetting.current)) {
    // A watch party passes none. It says itself when it begins and ends, and its
    // provider doesn't.
    final party = ref.watch(filmPartyProvider);
    final wasOn = party?.isOn;
    void hear() {
      if (party?.isOn != wasOn) ref.invalidateSelf();
    }

    party?.addListener(hear);
    ref.onDispose(() => party?.removeListener(hear));
  }
  return switch (shown.kind) {
    TitleKind.film => filmPlan(
      watched.last ?? watched.finished,
      copies: sourcesOf(shown.title),
    ),
    // A live channel is never resumed.
    TitleKind.live => const PlayThis(null),
    TitleKind.series => seriesPlan(
      seasons: [
        for (final number in shown.numbers)
          (
            number: number,
            // A season whose marks aren't known isn't here for the plan.
            episodes: watched.marks.containsKey(number)
                ? shown.here[number]
                : null,
          ),
      ],
      now: clock.now(),
      last: watched.last,
      finished: watched.finished,
      points: watched.places,
      markOf: watched.markOf,
      watchedIn: watched.elsewhere?.watchedIn,
      card: card,
      from: shown.title.facts?.opensAt,
      asked: ref.watch(titleAskedProvider(target, routeKey)),
      kind: ref.watch(titleKindPickProvider(target, routeKey)),
      passes: passedBy(ref.watch, fillers),
    ),
  };
}
